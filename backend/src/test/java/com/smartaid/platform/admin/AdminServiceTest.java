package com.smartaid.platform.admin;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.smartaid.platform.audit.AuditLogRepository;
import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.auth.HospitalPartnerRequest;
import com.smartaid.platform.auth.HospitalPartnerRequestRepository;
import com.smartaid.platform.auth.RoleRepository;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.healthcare.BloodBank;
import com.smartaid.platform.healthcare.BloodBankRepository;
import com.smartaid.platform.healthcare.LaboratoryRepository;
import com.smartaid.platform.healthcare.MedicalProviderRepository;
import com.smartaid.platform.healthcare.Pharmacy;
import com.smartaid.platform.healthcare.PharmacyRepository;
import com.smartaid.platform.incident.IncidentRepository;
import com.smartaid.platform.resource.AedDeviceRepository;
import com.smartaid.platform.resource.AmbulanceRepository;
import com.smartaid.platform.smarter.Hospital;
import com.smartaid.platform.smarter.HospitalCapabilityRepository;
import com.smartaid.platform.smarter.HospitalDtos;
import com.smartaid.platform.smarter.HospitalRepository;
import com.smartaid.platform.smarter.HospitalService;
import com.smartaid.platform.volunteer.VolunteerProfile;
import com.smartaid.platform.volunteer.VolunteerProfileRepository;
import java.lang.reflect.Field;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;

class AdminServiceTest {
    private UserAccountRepository users;
    private RoleRepository roles;
    private VolunteerProfileRepository volunteers;
    private IncidentRepository incidents;
    private HospitalRepository hospitals;
    private HospitalCapabilityRepository capabilities;
    private HospitalService hospitalService;
    private AmbulanceRepository ambulances;
    private AedDeviceRepository aeds;
    private AuditLogRepository auditLogs;
    private AuditService audit;
    private JdbcTemplate jdbc;
    private HospitalPartnerRequestRepository hospitalPartnerRequests;
    private PharmacyRepository pharmacies;
    private BloodBankRepository bloodBanks;
    private LaboratoryRepository laboratories;
    private MedicalProviderRepository medicalProviders;
    private AdminService service;

    @BeforeEach
    void setUp() {
        users = mock(UserAccountRepository.class);
        roles = mock(RoleRepository.class);
        volunteers = mock(VolunteerProfileRepository.class);
        incidents = mock(IncidentRepository.class);
        hospitals = mock(HospitalRepository.class);
        capabilities = mock(HospitalCapabilityRepository.class);
        hospitalService = new HospitalService(hospitals, capabilities);
        ambulances = mock(AmbulanceRepository.class);
        aeds = mock(AedDeviceRepository.class);
        auditLogs = mock(AuditLogRepository.class);
        audit = mock(AuditService.class);
        jdbc = mock(JdbcTemplate.class);
        hospitalPartnerRequests = mock(HospitalPartnerRequestRepository.class);
        pharmacies = mock(PharmacyRepository.class);
        bloodBanks = mock(BloodBankRepository.class);
        laboratories = mock(LaboratoryRepository.class);
        medicalProviders = mock(MedicalProviderRepository.class);

        service = new AdminService(
            users, roles, volunteers, incidents, hospitals, hospitalService,
            ambulances, aeds, auditLogs, audit, jdbc,
            hospitalPartnerRequests, pharmacies, bloodBanks, laboratories, medicalProviders
        );
    }

    @Test
    void getOverview_aggregates_system_entity_counts() {
        when(users.count()).thenReturn(25L);
        when(volunteers.count()).thenReturn(10L);
        when(volunteers.countByVerifiedFalse()).thenReturn(3L);
        when(hospitals.count()).thenReturn(4L);
        when(ambulances.count()).thenReturn(6L);
        when(aeds.count()).thenReturn(15L);
        when(incidents.countByStatusIn(any())).thenReturn(2L);

        AdminDtos.SystemOverview overview = service.getOverview();
        assertEquals(25L, overview.totalUsers());
        assertEquals(10L, overview.totalVolunteers());
        assertEquals(3L, overview.pendingVolunteerVerifications());
        assertEquals(4L, overview.totalHospitals());
        assertEquals(6L, overview.totalAmbulances());
        assertEquals(15L, overview.totalAeds());
        assertEquals(2L, overview.activeIncidents());
    }

    @Test
    void verifyVolunteer_updates_profile_and_audits_action() {
        UUID adminId = UUID.randomUUID();
        UUID volunteerId = UUID.randomUUID();
        VolunteerProfile profile = new VolunteerProfile(volunteerId);
        profile.setVerified(false);
        profile.setAvailable(true);

        when(volunteers.findById(volunteerId)).thenReturn(Optional.of(profile));

        service.verifyVolunteer(adminId, volunteerId);

        assertTrue(profile.isVerified());
        verify(volunteers).save(profile);
        verify(audit).record(eq(adminId), eq("VOLUNTEER_VERIFIED"), eq("VOLUNTEER_PROFILE"), eq(volunteerId), any());
    }

    @Test
    void createHospital_returns_enriched_dto_and_persists_capabilities() {
        UUID adminId = UUID.randomUUID();
        UUID hospitalId = UUID.randomUUID();
        when(hospitals.saveAndFlush(any(Hospital.class))).thenAnswer(inv -> {
            Hospital h = inv.getArgument(0);
            h.setId(hospitalId);
            return h;
        });

        AdminDtos.CreateHospitalRequest req = new AdminDtos.CreateHospitalRequest(
            "Cairo Trauma Center", 30.05, 31.23, 40, List.of("TRAUMA", "CARDIOLOGY"), List.of("TRAUMA_BAY")
        );

        HospitalDtos.HospitalResponse response = service.createHospital(adminId, req);

        assertEquals(hospitalId.toString(), response.id());
        assertEquals("Cairo Trauma Center", response.name());
        assertEquals(40, response.estimatedCongestion());
        assertTrue(response.verified());
        assertFalse(response.sandboxData());
        assertEquals(List.of("TRAUMA", "CARDIOLOGY"), response.specialties());
        assertEquals(List.of("TRAUMA_BAY"), response.resources());
        verify(jdbc).update(anyString(), eq(hospitalId), eq("TRAUMA"));
        verify(jdbc).update(anyString(), eq(hospitalId), eq("TRAUMA_BAY"));
        verify(audit).record(eq(adminId), eq("HOSPITAL_CREATED"), eq("HOSPITAL"), eq(hospitalId), any());
    }

    @Test
    void listPendingOrganizations_and_verifyOrganization_links_hospital_and_updates_status() throws Exception {
        UUID adminId = UUID.randomUUID();
        UUID partnerReqId = UUID.randomUUID();
        UUID applicantUserId = UUID.randomUUID();
        UUID createdHospitalId = UUID.randomUUID();
        UUID pharmacyId = UUID.randomUUID();
        UUID bankId = UUID.randomUUID();

        HospitalPartnerRequest partnerReq = new HospitalPartnerRequest(applicantUserId, "Maadi Heart Hospital", "REG-99");
        setField(partnerReq, "id", partnerReqId);

        Pharmacy pendingPharmacy = new Pharmacy("Zamalek Test Pharmacy", "Zamalek", 30.06, 31.22, "123", "24/7", false, true);
        setField(pendingPharmacy, "id", pharmacyId);
        pendingPharmacy.setVerificationStatus("PENDING");

        BloodBank pendingBank = new BloodBank("Giza Blood Center", "Giza", 30.01, 31.20, "456", false);
        setField(pendingBank, "id", bankId);
        pendingBank.setVerificationStatus("PENDING");

        when(hospitalPartnerRequests.findByStatusOrderByCreatedAtAsc("PENDING")).thenReturn(List.of(partnerReq));
        when(hospitals.findByVerifiedFalse()).thenReturn(List.of());
        when(pharmacies.findByVerificationStatusOrderByCreatedAtAsc("PENDING")).thenReturn(List.of(pendingPharmacy));
        when(bloodBanks.findByVerificationStatusOrderByCreatedAtAsc("PENDING")).thenReturn(List.of(pendingBank));
        when(laboratories.findByVerificationStatusOrderByCreatedAtAsc("PENDING")).thenReturn(List.of());
        when(medicalProviders.findByVerifiedFalseOrderByCreatedAtAsc()).thenReturn(List.of());
        when(users.findAllById(any())).thenReturn(List.of());

        List<AdminDtos.PendingOrganizationItem> pending = service.listPendingOrganizations();
        assertEquals(3, pending.size());

        when(hospitalPartnerRequests.findById(partnerReqId)).thenReturn(Optional.of(partnerReq));
        when(hospitals.findFirstByName("Maadi Heart Hospital")).thenReturn(Optional.empty());
        when(hospitals.saveAndFlush(any(Hospital.class))).thenAnswer(inv -> {
            Hospital h = inv.getArgument(0);
            h.setId(createdHospitalId);
            return h;
        });

        AdminDtos.VerifyOrganizationResponse approved = service.verifyOrganization(
            adminId, "HOSPITAL_PARTNER", partnerReqId,
            new AdminDtos.VerifyOrganizationRequest(true, "Verified docs", 29.96, 31.25)
        );
        assertTrue(approved.verified());
        assertEquals("APPROVED", approved.verificationStatus());
        assertEquals(createdHospitalId, approved.linkedHospitalId());
        assertEquals("APPROVED", partnerReq.getStatus());

        when(pharmacies.findById(pharmacyId)).thenReturn(Optional.of(pendingPharmacy));
        AdminDtos.VerifyOrganizationResponse declinedPharmacy = service.verifyOrganization(
            adminId, "PHARMACY", pharmacyId,
            new AdminDtos.VerifyOrganizationRequest(false, "Missing license")
        );
        assertFalse(declinedPharmacy.verified());
        assertEquals("DECLINED", declinedPharmacy.verificationStatus());
        assertEquals("DECLINED", pendingPharmacy.getVerificationStatus());
    }

    private void setField(Object target, String name, Object value) throws Exception {
        Field field = target.getClass().getDeclaredField(name);
        field.setAccessible(true);
        field.set(target, value);
    }
}
