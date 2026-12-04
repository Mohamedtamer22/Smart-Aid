package com.smartaid.platform.security;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.smartaid.platform.auth.HospitalPartnerRequest;
import com.smartaid.platform.auth.HospitalPartnerRequestRepository;
import com.smartaid.platform.exception.ApiException;
import com.smartaid.platform.healthcare.BloodBankRepository;
import com.smartaid.platform.healthcare.LaboratoryRepository;
import com.smartaid.platform.healthcare.MedicalProviderRepository;
import com.smartaid.platform.healthcare.MedicineOrder;
import com.smartaid.platform.healthcare.OrganizationAccessGuard;
import com.smartaid.platform.healthcare.PharmacyRepository;
import java.util.Arrays;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.authority.SimpleGrantedAuthority;

class OrganizationAccessGuardTest {
    private HospitalPartnerRequestRepository hospitalPartnerRequests;
    private PharmacyRepository pharmacies;
    private BloodBankRepository bloodBanks;
    private LaboratoryRepository laboratories;
    private MedicalProviderRepository medicalProviders;
    private OrganizationAccessGuard guard;

    @BeforeEach
    void setUp() {
        hospitalPartnerRequests = mock(HospitalPartnerRequestRepository.class);
        pharmacies = mock(PharmacyRepository.class);
        bloodBanks = mock(BloodBankRepository.class);
        laboratories = mock(LaboratoryRepository.class);
        medicalProviders = mock(MedicalProviderRepository.class);
        guard = new OrganizationAccessGuard(
                hospitalPartnerRequests, pharmacies, bloodBanks, laboratories, medicalProviders
        );
    }

    private Authentication auth(UUID userId, String... roles) {
        return new UsernamePasswordAuthenticationToken(
                userId,
                null,
                Arrays.stream(roles).map(r -> new SimpleGrantedAuthority("ROLE_" + r)).toList()
        );
    }

    @Test
    void hospitalAccess_enforcesVerifiedPartnerOwnership_andAllowsAdminOrEms() {
        UUID hospUserA = UUID.randomUUID();
        UUID hospUserPending = UUID.randomUUID();
        UUID hospA = UUID.randomUUID();
        UUID hospB = UUID.randomUUID();

        HospitalPartnerRequest approved = new HospitalPartnerRequest(hospUserA, "Hospital A", "REG-A");
        approved.setStatus("APPROVED");
        approved.setHospitalId(hospA);
        when(hospitalPartnerRequests.findByUserId(hospUserA)).thenReturn(Optional.of(approved));

        HospitalPartnerRequest pending = new HospitalPartnerRequest(hospUserPending, "Pending Hospital", "REG-P");
        pending.setStatus("PENDING");
        when(hospitalPartnerRequests.findByUserId(hospUserPending)).thenReturn(Optional.of(pending));

        assertEquals(hospA, guard.requireVerifiedHospitalId(hospUserA));
        guard.assertHospitalAccess(auth(hospUserA, "HOSPITAL"), hospA);

        ApiException crossHosp = assertThrows(ApiException.class,
                () -> guard.assertHospitalAccess(auth(hospUserA, "HOSPITAL"), hospB));
        assertEquals(HttpStatus.FORBIDDEN, crossHosp.status());
        assertEquals("ACCESS_DENIED", crossHosp.code());

        ApiException pendingEx = assertThrows(ApiException.class,
                () -> guard.assertHospitalAccess(auth(hospUserPending, "HOSPITAL"), hospB));
        assertEquals(HttpStatus.FORBIDDEN, pendingEx.status());
        assertEquals("HOSPITAL_NOT_VERIFIED", pendingEx.code());

        guard.assertHospitalAccess(auth(UUID.randomUUID(), "EMS"), hospB);
        guard.assertHospitalAccess(auth(UUID.randomUUID(), "ADMIN"), hospB);
    }

    @Test
    void pharmacyBloodBankLabProviderOwnership_rejectsCrossOrgAndAllowsOwnerOrAdmin() {
        UUID pharmUserA = UUID.randomUUID();
        UUID pharmA = UUID.randomUUID();
        UUID pharmB = UUID.randomUUID();
        when(pharmacies.existsByIdAndOwnerUserId(pharmA, pharmUserA)).thenReturn(true);
        when(pharmacies.existsByIdAndOwnerUserId(pharmB, pharmUserA)).thenReturn(false);

        guard.assertPharmacyOwner(auth(pharmUserA, "PHARMACIST"), pharmA);
        assertEquals("ACCESS_DENIED", assertThrows(ApiException.class,
                () -> guard.assertPharmacyOwner(auth(pharmUserA, "PHARMACIST"), pharmB)).code());
        assertEquals("ACCESS_DENIED", assertThrows(ApiException.class,
                () -> guard.assertPharmacyOwner(auth(pharmUserA, "USER"), pharmA)).code());

        UUID bankUserA = UUID.randomUUID();
        UUID bankA = UUID.randomUUID();
        UUID bankB = UUID.randomUUID();
        when(bloodBanks.existsByIdAndOwnerUserId(bankA, bankUserA)).thenReturn(true);
        guard.assertBloodBankOwner(auth(bankUserA, "BLOOD_BANK_STAFF"), bankA);
        assertEquals("ACCESS_DENIED", assertThrows(ApiException.class,
                () -> guard.assertBloodBankOwner(auth(bankUserA, "BLOOD_BANK_STAFF"), bankB)).code());

        UUID labUserA = UUID.randomUUID();
        UUID labA = UUID.randomUUID();
        UUID labB = UUID.randomUUID();
        when(laboratories.existsByIdAndOwnerUserId(labA, labUserA)).thenReturn(true);
        guard.assertLabOwner(auth(labUserA, "LAB_STAFF"), labA);
        assertEquals("ACCESS_DENIED", assertThrows(ApiException.class,
                () -> guard.assertLabOwner(auth(labUserA, "LAB_STAFF"), labB)).code());
        guard.assertLabResultAuthor(auth(UUID.randomUUID(), "DOCTOR"), labB);

        UUID docUserA = UUID.randomUUID();
        UUID provA = UUID.randomUUID();
        UUID provB = UUID.randomUUID();
        when(medicalProviders.existsByIdAndOwnerUserId(provA, docUserA)).thenReturn(true);
        guard.assertProviderOwner(auth(docUserA, "DOCTOR"), provA);
        assertEquals("ACCESS_DENIED", assertThrows(ApiException.class,
                () -> guard.assertProviderOwner(auth(docUserA, "DOCTOR"), provB)).code());

        guard.assertPharmacyOwner(auth(UUID.randomUUID(), "ADMIN"), pharmB);
        guard.assertBloodBankOwner(auth(UUID.randomUUID(), "ADMIN"), bankB);
        guard.assertLabOwner(auth(UUID.randomUUID(), "ADMIN"), labB);
        guard.assertProviderOwner(auth(UUID.randomUUID(), "ADMIN"), provB);
    }

    @Test
    void deliveryTrackAccess_allowsOrderOwnerOwningPharmacistEmsAdmin_andRejectsBystanderOrOtherPharmacist() {
        UUID patientA = UUID.randomUUID();
        UUID bystanderB = UUID.randomUUID();
        UUID pharmOwnerA = UUID.randomUUID();
        UUID pharmOwnerB = UUID.randomUUID();
        UUID pharmA = UUID.randomUUID();
        UUID medId = UUID.randomUUID();

        MedicineOrder order = new MedicineOrder(patientA, pharmA, medId, 1, true, "Cairo");
        when(pharmacies.existsByIdAndOwnerUserId(pharmA, pharmOwnerA)).thenReturn(true);
        when(pharmacies.existsByIdAndOwnerUserId(pharmA, pharmOwnerB)).thenReturn(false);

        guard.assertDeliveryTrackAccess(auth(patientA, "USER"), order);
        guard.assertDeliveryTrackAccess(auth(pharmOwnerA, "PHARMACIST"), order);
        guard.assertDeliveryTrackAccess(auth(UUID.randomUUID(), "EMS"), order);
        guard.assertDeliveryTrackAccess(auth(UUID.randomUUID(), "ADMIN"), order);

        assertEquals("ACCESS_DENIED", assertThrows(ApiException.class,
                () -> guard.assertDeliveryTrackAccess(auth(bystanderB, "USER"), order)).code());
        assertEquals("ACCESS_DENIED", assertThrows(ApiException.class,
                () -> guard.assertDeliveryTrackAccess(auth(pharmOwnerB, "PHARMACIST"), order)).code());
    }
}
