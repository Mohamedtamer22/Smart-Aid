package com.smartaid.platform.healthcare;

import com.smartaid.platform.auth.HospitalPartnerRequest;
import com.smartaid.platform.auth.HospitalPartnerRequestRepository;
import com.smartaid.platform.exception.ApiException;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.stereotype.Component;

@Component
public class OrganizationAccessGuard {
    private final HospitalPartnerRequestRepository hospitalPartnerRequests;
    private final PharmacyRepository pharmacies;
    private final BloodBankRepository bloodBanks;
    private final LaboratoryRepository laboratories;
    private final MedicalProviderRepository medicalProviders;

    public OrganizationAccessGuard(
            HospitalPartnerRequestRepository hospitalPartnerRequests,
            PharmacyRepository pharmacies,
            BloodBankRepository bloodBanks,
            LaboratoryRepository laboratories,
            MedicalProviderRepository medicalProviders
    ) {
        this.hospitalPartnerRequests = hospitalPartnerRequests;
        this.pharmacies = pharmacies;
        this.bloodBanks = bloodBanks;
        this.laboratories = laboratories;
        this.medicalProviders = medicalProviders;
    }

    public UUID userId(Authentication auth) {
        if (auth == null || !(auth.getPrincipal() instanceof UUID id)) {
            throw new ApiException(HttpStatus.UNAUTHORIZED, "UNAUTHENTICATED", "Authentication is required");
        }
        return id;
    }

    public boolean hasRole(Authentication auth, String roleCode) {
        if (auth == null || roleCode == null) {
            return false;
        }
        String expected = "ROLE_" + roleCode;
        return auth.getAuthorities().stream()
                .map(GrantedAuthority::getAuthority)
                .anyMatch(a -> expected.equals(a) || roleCode.equals(a));
    }

    public boolean isAdmin(Authentication auth) {
        return hasRole(auth, "ADMIN");
    }

    public UUID requireVerifiedHospitalId(UUID userId) {
        HospitalPartnerRequest req = hospitalPartnerRequests.findByUserId(userId)
                .orElseThrow(() -> new ApiException(
                        HttpStatus.FORBIDDEN,
                        "HOSPITAL_NOT_VERIFIED",
                        "Hospital partner account has not been verified by an administrator"
                ));
        if (!"APPROVED".equalsIgnoreCase(req.getStatus()) || req.getHospitalId() == null) {
            throw new ApiException(
                    HttpStatus.FORBIDDEN,
                    "HOSPITAL_NOT_VERIFIED",
                    "Hospital partner verification is pending or unlinked"
            );
        }
        return req.getHospitalId();
    }

    public void assertVerifiedHospitalIfHospitalRole(Authentication auth) {
        if (isAdmin(auth)) {
            return;
        }
        if (hasRole(auth, "HOSPITAL") && !hasRole(auth, "EMS")) {
            requireVerifiedHospitalId(userId(auth));
        }
    }

    public void assertHospitalAccess(Authentication auth, UUID targetHospitalId) {
        if (isAdmin(auth) || hasRole(auth, "EMS")) {
            return;
        }
        if (hasRole(auth, "HOSPITAL")) {
            UUID ownHospitalId = requireVerifiedHospitalId(userId(auth));
            if (!ownHospitalId.equals(targetHospitalId)) {
                throw new ApiException(
                        HttpStatus.FORBIDDEN,
                        "ACCESS_DENIED",
                        "You are only authorized to manage your own verified hospital facility"
                );
            }
            return;
        }
        throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "Hospital authorization required");
    }

    public void assertPharmacyOwner(Authentication auth, UUID pharmacyId) {
        if (isAdmin(auth)) {
            return;
        }
        if (hasRole(auth, "PHARMACIST") && pharmacies.existsByIdAndOwnerUserId(pharmacyId, userId(auth))) {
            return;
        }
        throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "You do not own or manage this pharmacy");
    }

    public Set<UUID> ownedPharmacyIds(UUID userId) {
        return pharmacies.findByOwnerUserId(userId).stream()
                .map(Pharmacy::getId)
                .collect(Collectors.toSet());
    }

    public void assertBloodBankOwner(Authentication auth, UUID bloodBankId) {
        if (isAdmin(auth)) {
            return;
        }
        if (hasRole(auth, "BLOOD_BANK_STAFF") && bloodBanks.existsByIdAndOwnerUserId(bloodBankId, userId(auth))) {
            return;
        }
        throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "You do not own or manage this blood bank");
    }

    public Set<UUID> ownedBloodBankIds(UUID userId) {
        return bloodBanks.findByOwnerUserId(userId).stream()
                .map(BloodBank::getId)
                .collect(Collectors.toSet());
    }

    public void assertLabOwner(Authentication auth, UUID labId) {
        if (isAdmin(auth)) {
            return;
        }
        if (hasRole(auth, "LAB_STAFF") && laboratories.existsByIdAndOwnerUserId(labId, userId(auth))) {
            return;
        }
        throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "You do not own or manage this laboratory");
    }

    public void assertLabResultAuthor(Authentication auth, UUID labId) {
        if (isAdmin(auth) || hasRole(auth, "DOCTOR")) {
            return;
        }
        if (hasRole(auth, "LAB_STAFF") && laboratories.existsByIdAndOwnerUserId(labId, userId(auth))) {
            return;
        }
        throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "You are not authorized to publish results for this laboratory");
    }

    public Set<UUID> ownedLabIds(UUID userId) {
        return laboratories.findByOwnerUserId(userId).stream()
                .map(Laboratory::getId)
                .collect(Collectors.toSet());
    }

    public void assertProviderOwner(Authentication auth, UUID providerId) {
        if (isAdmin(auth)) {
            return;
        }
        if (hasRole(auth, "DOCTOR") && medicalProviders.existsByIdAndOwnerUserId(providerId, userId(auth))) {
            return;
        }
        throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "You do not own or manage this medical provider profile");
    }

    public Set<UUID> ownedProviderIds(UUID userId) {
        return medicalProviders.findByOwnerUserId(userId).stream()
                .map(MedicalProvider::getId)
                .collect(Collectors.toSet());
    }

    public void assertDeliveryTrackAccess(Authentication auth, MedicineOrder order) {
        if (isAdmin(auth) || hasRole(auth, "EMS")) {
            return;
        }
        UUID actorId = userId(auth);
        if (order != null && order.getUserId().equals(actorId)) {
            return;
        }
        if (order != null && hasRole(auth, "PHARMACIST")
                && pharmacies.existsByIdAndOwnerUserId(order.getPharmacyId(), actorId)) {
            return;
        }
        throw new ApiException(
                HttpStatus.FORBIDDEN,
                "ACCESS_DENIED",
                "You are not authorized to track this medical delivery"
        );
    }
}
