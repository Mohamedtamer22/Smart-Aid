package com.smartaid.platform.admin;

import com.smartaid.platform.audit.AuditLog;
import com.smartaid.platform.audit.AuditLogRepository;
import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.auth.HospitalPartnerRequest;
import com.smartaid.platform.auth.HospitalPartnerRequestRepository;
import com.smartaid.platform.auth.Role;
import com.smartaid.platform.auth.RoleRepository;
import com.smartaid.platform.auth.UserAccount;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.exception.ApiException;
import com.smartaid.platform.healthcare.BloodBank;
import com.smartaid.platform.healthcare.BloodBankRepository;
import com.smartaid.platform.healthcare.Laboratory;
import com.smartaid.platform.healthcare.LaboratoryRepository;
import com.smartaid.platform.healthcare.MedicalProvider;
import com.smartaid.platform.healthcare.MedicalProviderRepository;
import com.smartaid.platform.healthcare.Pharmacy;
import com.smartaid.platform.healthcare.PharmacyRepository;
import com.smartaid.platform.incident.IncidentRepository;
import com.smartaid.platform.incident.IncidentStatus;
import com.smartaid.platform.resource.AedDeviceRepository;
import com.smartaid.platform.resource.AmbulanceRepository;
import com.smartaid.platform.smarter.Hospital;
import com.smartaid.platform.smarter.HospitalDtos;
import com.smartaid.platform.smarter.HospitalRepository;
import com.smartaid.platform.smarter.HospitalService;
import com.smartaid.platform.volunteer.VolunteerProfile;
import com.smartaid.platform.volunteer.VolunteerProfileRepository;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

@Service
public class AdminService {
    private final UserAccountRepository users;
    private final RoleRepository roles;
    private final VolunteerProfileRepository volunteers;
    private final IncidentRepository incidents;
    private final HospitalRepository hospitals;
    private final HospitalService hospitalService;
    private final AmbulanceRepository ambulances;
    private final AedDeviceRepository aeds;
    private final AuditLogRepository auditLogs;
    private final AuditService audit;
    private final JdbcTemplate jdbc;
    private final HospitalPartnerRequestRepository hospitalPartnerRequests;
    private final PharmacyRepository pharmacies;
    private final BloodBankRepository bloodBanks;
    private final LaboratoryRepository laboratories;
    private final MedicalProviderRepository medicalProviders;

    public AdminService(
        UserAccountRepository users,
        RoleRepository roles,
        VolunteerProfileRepository volunteers,
        IncidentRepository incidents,
        HospitalRepository hospitals,
        HospitalService hospitalService,
        AmbulanceRepository ambulances,
        AedDeviceRepository aeds,
        AuditLogRepository auditLogs,
        AuditService audit,
        JdbcTemplate jdbc
    ) {
        this(users, roles, volunteers, incidents, hospitals, hospitalService, ambulances, aeds, auditLogs, audit, jdbc,
            null, null, null, null, null);
    }

    @Autowired
    public AdminService(
        UserAccountRepository users,
        RoleRepository roles,
        VolunteerProfileRepository volunteers,
        IncidentRepository incidents,
        HospitalRepository hospitals,
        HospitalService hospitalService,
        AmbulanceRepository ambulances,
        AedDeviceRepository aeds,
        AuditLogRepository auditLogs,
        AuditService audit,
        JdbcTemplate jdbc,
        HospitalPartnerRequestRepository hospitalPartnerRequests,
        PharmacyRepository pharmacies,
        BloodBankRepository bloodBanks,
        LaboratoryRepository laboratories,
        MedicalProviderRepository medicalProviders
    ) {
        this.users = users;
        this.roles = roles;
        this.volunteers = volunteers;
        this.incidents = incidents;
        this.hospitals = hospitals;
        this.hospitalService = hospitalService;
        this.ambulances = ambulances;
        this.aeds = aeds;
        this.auditLogs = auditLogs;
        this.audit = audit;
        this.jdbc = jdbc;
        this.hospitalPartnerRequests = hospitalPartnerRequests;
        this.pharmacies = pharmacies;
        this.bloodBanks = bloodBanks;
        this.laboratories = laboratories;
        this.medicalProviders = medicalProviders;
    }

    public AdminDtos.SystemOverview getOverview() {
        long totalUsers = users.count();
        long totalVolunteers = volunteers.count();
        long pendingVolunteers = volunteers.countByVerifiedFalse();
        long activeIncidents = incidents.countByStatusIn(List.of(
            IncidentStatus.NEW, IncidentStatus.SEARCHING, IncidentStatus.RESPONDER_ASSIGNED,
            IncidentStatus.EMS_ASSIGNED, IncidentStatus.AMBULANCE_ASSIGNED, IncidentStatus.IN_TRANSIT
        ));
        long totalHospitals = hospitals.count();
        long totalAmbulances = ambulances.count();
        long totalAeds = aeds.count();

        return new AdminDtos.SystemOverview(
            totalUsers,
            totalVolunteers,
            pendingVolunteers,
            activeIncidents,
            totalHospitals,
            totalAmbulances,
            totalAeds
        );
    }

    public List<AdminDtos.UserSummary> listUsers() {
        return users.findAll().stream().map(u -> new AdminDtos.UserSummary(
            u.getId(),
            u.getEmail(),
            u.getDisplayName(),
            u.isEnabled(),
            u.getRoles().stream().map(Role::getCode).toList(),
            u.getCreatedAt()
        )).toList();
    }

    @Transactional
    public AdminDtos.UserSummary updateUserRoles(UUID adminId, UUID targetUserId, List<String> roleCodes) {
        UserAccount user = users.findById(targetUserId)
            .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "User not found"));

        Set<Role> newRoles = new HashSet<>();
        for (String code : roleCodes) {
            Role role = roles.findByCode(code.toUpperCase())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.BAD_REQUEST, "Unknown role: " + code));
            newRoles.add(role);
        }

        user.setRoles(newRoles);
        UserAccount saved = users.save(user);

        audit.record(adminId, "USER_ROLES_UPDATED", "USER", targetUserId, Map.of("roles", roleCodes));

        return new AdminDtos.UserSummary(
            saved.getId(),
            saved.getEmail(),
            saved.getDisplayName(),
            saved.isEnabled(),
            saved.getRoles().stream().map(Role::getCode).toList(),
            saved.getCreatedAt()
        );
    }

    @Transactional
    public AdminDtos.UserSummary updateUserStatus(UUID adminId, UUID targetUserId, boolean enabled) {
        UserAccount user = users.findById(targetUserId)
            .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "User not found"));

        user.setEnabled(enabled);
        UserAccount saved = users.save(user);

        audit.record(adminId, "USER_STATUS_UPDATED", "USER", targetUserId, Map.of("enabled", enabled));

        return new AdminDtos.UserSummary(
            saved.getId(),
            saved.getEmail(),
            saved.getDisplayName(),
            saved.isEnabled(),
            saved.getRoles().stream().map(Role::getCode).toList(),
            saved.getCreatedAt()
        );
    }

    public List<AdminDtos.VolunteerSummary> listVolunteers() {
        return volunteers.findAll().stream().map(v -> {
            UserAccount account = users.findById(v.getUserId()).orElse(null);
            String email = account != null ? account.getEmail() : "unknown";
            String name = account != null ? account.getDisplayName() : "Unknown Volunteer";
            return new AdminDtos.VolunteerSummary(
                v.getUserId(),
                email,
                name,
                v.isVerified(),
                v.isAvailable(),
                v.getLatitude(),
                v.getLongitude(),
                v.getUpdatedAt()
            );
        }).toList();
    }

    @Transactional
    public void verifyVolunteer(UUID adminId, UUID volunteerId) {
        VolunteerProfile profile = volunteers.findById(volunteerId)
            .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Volunteer profile not found"));

        profile.setVerified(true);
        volunteers.save(profile);

        audit.record(adminId, "VOLUNTEER_VERIFIED", "VOLUNTEER_PROFILE", volunteerId, Map.of());
    }

    @Transactional
    public HospitalDtos.HospitalResponse createHospital(UUID adminId, AdminDtos.CreateHospitalRequest request) {
        Hospital hospital = new Hospital(
            request.name(),
            request.latitude(),
            request.longitude(),
            true,
            request.estimatedCongestion() != null ? request.estimatedCongestion() : 25
        );
        Hospital saved = hospitals.saveAndFlush(hospital);

        List<String> specialties = request.specialties() != null
            ? request.specialties().stream().filter(s -> s != null && !s.isBlank()).map(String::trim).distinct().toList()
            : List.of();
        for (String spec : specialties) {
            jdbc.update("INSERT INTO hospital_specialties (hospital_id, specialty, verified) VALUES (?, ?, true) ON CONFLICT DO NOTHING",
                saved.getId(), spec);
        }

        List<String> resources = request.resources() != null
            ? request.resources().stream().filter(r -> r != null && !r.isBlank()).map(String::trim).distinct().toList()
            : List.of();
        for (String res : resources) {
            jdbc.update("INSERT INTO hospital_resources (hospital_id, resource_code, available, verified_at) VALUES (?, ?, true, now()) ON CONFLICT DO NOTHING",
                saved.getId(), res);
        }

        audit.record(adminId, "HOSPITAL_CREATED", "HOSPITAL", saved.getId(), Map.of("name", request.name()));
        return hospitalService.toResponse(saved, specialties, resources);
    }

    public List<AdminDtos.AuditLogEntry> listAuditLogs() {
        return auditLogs.findTop50ByOrderByCreatedAtDesc().stream().map(log -> new AdminDtos.AuditLogEntry(
            log.getId(),
            log.getActorId(),
            log.getAction(),
            log.getEntityType(),
            log.getEntityId(),
            log.getTraceId(),
            log.getCreatedAt()
        )).toList();
    }

    @Transactional(readOnly = true)
    public List<AdminDtos.PendingOrganizationItem> listPendingOrganizations() {
        List<AdminDtos.PendingOrganizationItem> items = new ArrayList<>();
        Set<UUID> ownerIds = new HashSet<>();

        List<HospitalPartnerRequest> pendingPartners = hospitalPartnerRequests != null
            ? hospitalPartnerRequests.findByStatusOrderByCreatedAtAsc("PENDING") : List.of();
        pendingPartners.forEach(r -> { if (r.getUserId() != null) ownerIds.add(r.getUserId()); });

        List<Hospital> unverifiedHospitals = hospitals.findByVerifiedFalse();

        List<Pharmacy> pendingPharmacies = pharmacies != null
            ? pharmacies.findByVerificationStatusOrderByCreatedAtAsc("PENDING") : List.of();
        pendingPharmacies.forEach(p -> { if (p.getOwnerUserId() != null) ownerIds.add(p.getOwnerUserId()); });

        List<BloodBank> pendingBanks = bloodBanks != null
            ? bloodBanks.findByVerificationStatusOrderByCreatedAtAsc("PENDING") : List.of();
        pendingBanks.forEach(b -> { if (b.getOwnerUserId() != null) ownerIds.add(b.getOwnerUserId()); });

        List<Laboratory> pendingLabs = laboratories != null
            ? laboratories.findByVerificationStatusOrderByCreatedAtAsc("PENDING") : List.of();
        pendingLabs.forEach(l -> { if (l.getOwnerUserId() != null) ownerIds.add(l.getOwnerUserId()); });

        List<MedicalProvider> unverifiedProviders = medicalProviders != null
            ? medicalProviders.findByVerifiedFalseOrderByCreatedAtAsc() : List.of();
        unverifiedProviders.forEach(pr -> { if (pr.getOwnerUserId() != null) ownerIds.add(pr.getOwnerUserId()); });

        Map<UUID, String> emailByUserId = new HashMap<>();
        if (!ownerIds.isEmpty()) {
            users.findAllById(ownerIds).forEach(u -> emailByUserId.put(u.getId(), u.getEmail()));
        }

        for (HospitalPartnerRequest req : pendingPartners) {
            items.add(new AdminDtos.PendingOrganizationItem(
                "HOSPITAL_PARTNER", req.getId(), req.getOrganizationName(), req.getRegistrationNumber(),
                null, null, req.getUserId(), emailByUserId.get(req.getUserId()),
                req.getStatus(), false, req.getLatitude(), req.getLongitude(), req.getCreatedAt()
            ));
        }
        for (Hospital hosp : unverifiedHospitals) {
            items.add(new AdminDtos.PendingOrganizationItem(
                "HOSPITAL", hosp.getId(), hosp.getName(), null,
                null, null, null, null,
                "PENDING", hosp.isVerified(), hosp.getLatitude(), hosp.getLongitude(), hosp.getUpdatedAt()
            ));
        }
        for (Pharmacy ph : pendingPharmacies) {
            items.add(new AdminDtos.PendingOrganizationItem(
                "PHARMACY", ph.getId(), ph.getName(), null,
                ph.getAddress(), ph.getPhone(), ph.getOwnerUserId(), emailByUserId.get(ph.getOwnerUserId()),
                ph.getVerificationStatus(), ph.isVerified(), ph.getLatitude(), ph.getLongitude(), ph.getCreatedAt()
            ));
        }
        for (BloodBank bb : pendingBanks) {
            items.add(new AdminDtos.PendingOrganizationItem(
                "BLOOD_BANK", bb.getId(), bb.getName(), null,
                bb.getAddress(), bb.getPhone(), bb.getOwnerUserId(), emailByUserId.get(bb.getOwnerUserId()),
                bb.getVerificationStatus(), bb.isVerified(), bb.getLatitude(), bb.getLongitude(), bb.getCreatedAt()
            ));
        }
        for (Laboratory lab : pendingLabs) {
            items.add(new AdminDtos.PendingOrganizationItem(
                "LABORATORY", lab.getId(), lab.getName(), null,
                lab.getAddress(), lab.getPhone(), lab.getOwnerUserId(), emailByUserId.get(lab.getOwnerUserId()),
                lab.getVerificationStatus(), lab.isVerified(), lab.getLatitude(), lab.getLongitude(), lab.getCreatedAt()
            ));
        }
        for (MedicalProvider pr : unverifiedProviders) {
            items.add(new AdminDtos.PendingOrganizationItem(
                "PROVIDER", pr.getId(), pr.getName(), null,
                pr.getAddress(), pr.getPhone(), pr.getOwnerUserId(), emailByUserId.get(pr.getOwnerUserId()),
                "PENDING", pr.isVerified(), pr.getLatitude(), pr.getLongitude(), pr.getCreatedAt()
            ));
        }

        items.sort(Comparator.comparing(
            AdminDtos.PendingOrganizationItem::createdAt,
            Comparator.nullsLast(Comparator.naturalOrder())
        ));
        return items;
    }

    @Transactional
    public AdminDtos.VerifyOrganizationResponse verifyOrganization(
        UUID adminId,
        String rawOrgType,
        UUID id,
        AdminDtos.VerifyOrganizationRequest request
    ) {
        String orgType = rawOrgType == null ? "" : rawOrgType.trim().toUpperCase(Locale.ROOT);
        boolean approved = Boolean.TRUE.equals(request.approved());
        Instant now = Instant.now();
        String notes = request.notes() != null && !request.notes().isBlank() ? request.notes().trim() : null;

        return switch (orgType) {
            case "HOSPITAL_PARTNER" -> {
                if (hospitalPartnerRequests == null) {
                    throw new ApiException(HttpStatus.NOT_FOUND, "ORG_NOT_FOUND", "Hospital partner repository unavailable");
                }
                HospitalPartnerRequest partner = hospitalPartnerRequests.findById(id)
                    .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "HOSPITAL_REQUEST_NOT_FOUND", "Hospital partner request not found"));
                partner.setReviewedBy(adminId);
                partner.setReviewedAt(now);
                partner.setReviewNotes(notes);
                if (approved) {
                    partner.setStatus("APPROVED");
                    UUID hospitalId = partner.getHospitalId();
                    if (hospitalId == null) {
                        Hospital hospital = hospitals.findFirstByName(partner.getOrganizationName()).orElse(null);
                        if (hospital == null) {
                            double lat = request.latitude() != null ? request.latitude()
                                : (partner.getLatitude() != null ? partner.getLatitude() : 30.0444);
                            double lon = request.longitude() != null ? request.longitude()
                                : (partner.getLongitude() != null ? partner.getLongitude() : 31.2357);
                            hospital = hospitals.saveAndFlush(new Hospital(partner.getOrganizationName(), lat, lon, true, 25));
                        } else if (!hospital.isVerified()) {
                            hospital.setVerified(true);
                            hospital.setUpdatedAt(now);
                            hospital = hospitals.save(hospital);
                        }
                        hospitalId = hospital.getId();
                        partner.setHospitalId(hospitalId);
                    } else {
                        hospitals.findById(hospitalId).ifPresent(h -> {
                            h.setVerified(true);
                            h.setUpdatedAt(now);
                            hospitals.save(h);
                        });
                    }
                    hospitalPartnerRequests.save(partner);
                    audit.record(adminId, "ORGANIZATION_VERIFIED", "HOSPITAL_PARTNER", id,
                        Map.of("approved", true, "hospitalId", Objects.toString(hospitalId, "")));
                    yield new AdminDtos.VerifyOrganizationResponse(
                        "HOSPITAL_PARTNER", partner.getId(), partner.getOrganizationName(),
                        true, "APPROVED", hospitalId, notes, now
                    );
                } else {
                    partner.setStatus("DECLINED");
                    hospitalPartnerRequests.save(partner);
                    audit.record(adminId, "ORGANIZATION_VERIFIED", "HOSPITAL_PARTNER", id, Map.of("approved", false));
                    yield new AdminDtos.VerifyOrganizationResponse(
                        "HOSPITAL_PARTNER", partner.getId(), partner.getOrganizationName(),
                        false, "DECLINED", partner.getHospitalId(), notes, now
                    );
                }
            }
            case "HOSPITAL" -> {
                Hospital hospital = hospitals.findById(id)
                    .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "HOSPITAL_NOT_FOUND", "Hospital not found"));
                hospital.setVerified(approved);
                hospital.setUpdatedAt(now);
                hospitals.save(hospital);
                String status = approved ? "VERIFIED" : "DECLINED";
                audit.record(adminId, "ORGANIZATION_VERIFIED", "HOSPITAL", id, Map.of("approved", approved));
                yield new AdminDtos.VerifyOrganizationResponse(
                    "HOSPITAL", hospital.getId(), hospital.getName(), approved, status, hospital.getId(), notes, now
                );
            }
            case "PHARMACY" -> {
                if (pharmacies == null) throw new ApiException(HttpStatus.NOT_FOUND, "PHARMACY_NOT_FOUND", "Pharmacy not found");
                Pharmacy ph = pharmacies.findById(id)
                    .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "PHARMACY_NOT_FOUND", "Pharmacy not found"));
                String status = approved ? "VERIFIED" : "DECLINED";
                ph.setVerified(approved);
                ph.setVerificationStatus(status);
                ph.setVerifiedBy(adminId);
                ph.setVerifiedAt(now);
                pharmacies.save(ph);
                audit.record(adminId, "ORGANIZATION_VERIFIED", "PHARMACY", id, Map.of("approved", approved));
                yield new AdminDtos.VerifyOrganizationResponse("PHARMACY", ph.getId(), ph.getName(), approved, status, null, notes, now);
            }
            case "BLOOD_BANK" -> {
                if (bloodBanks == null) throw new ApiException(HttpStatus.NOT_FOUND, "BLOOD_BANK_NOT_FOUND", "Blood bank not found");
                BloodBank bb = bloodBanks.findById(id)
                    .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "BLOOD_BANK_NOT_FOUND", "Blood bank not found"));
                String status = approved ? "VERIFIED" : "DECLINED";
                bb.setVerified(approved);
                bb.setVerificationStatus(status);
                bb.setVerifiedBy(adminId);
                bb.setVerifiedAt(now);
                bloodBanks.save(bb);
                audit.record(adminId, "ORGANIZATION_VERIFIED", "BLOOD_BANK", id, Map.of("approved", approved));
                yield new AdminDtos.VerifyOrganizationResponse("BLOOD_BANK", bb.getId(), bb.getName(), approved, status, null, notes, now);
            }
            case "LABORATORY" -> {
                if (laboratories == null) throw new ApiException(HttpStatus.NOT_FOUND, "LABORATORY_NOT_FOUND", "Laboratory not found");
                Laboratory lab = laboratories.findById(id)
                    .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "LABORATORY_NOT_FOUND", "Laboratory not found"));
                String status = approved ? "VERIFIED" : "DECLINED";
                lab.setVerified(approved);
                lab.setVerificationStatus(status);
                lab.setVerifiedBy(adminId);
                lab.setVerifiedAt(now);
                laboratories.save(lab);
                audit.record(adminId, "ORGANIZATION_VERIFIED", "LABORATORY", id, Map.of("approved", approved));
                yield new AdminDtos.VerifyOrganizationResponse("LABORATORY", lab.getId(), lab.getName(), approved, status, null, notes, now);
            }
            case "PROVIDER" -> {
                if (medicalProviders == null) throw new ApiException(HttpStatus.NOT_FOUND, "PROVIDER_NOT_FOUND", "Medical provider not found");
                MedicalProvider pr = medicalProviders.findById(id)
                    .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "PROVIDER_NOT_FOUND", "Medical provider not found"));
                pr.setVerified(approved);
                medicalProviders.save(pr);
                String status = approved ? "VERIFIED" : "DECLINED";
                audit.record(adminId, "ORGANIZATION_VERIFIED", "PROVIDER", id, Map.of("approved", approved));
                yield new AdminDtos.VerifyOrganizationResponse("PROVIDER", pr.getId(), pr.getName(), approved, status, null, notes, now);
            }
            default -> throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_ORG_TYPE",
                "orgType must be one of HOSPITAL_PARTNER, HOSPITAL, PHARMACY, BLOOD_BANK, LABORATORY, PROVIDER");
        };
    }
}
