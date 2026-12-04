package com.smartaid.platform.healthcare;

import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.auth.UserAccount;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.exception.ApiException;
import com.smartaid.platform.incident.EmergencyNotificationService;
import com.smartaid.platform.incident.Incident;
import com.smartaid.platform.incident.IncidentRepository;
import com.smartaid.platform.smarter.Hospital;
import com.smartaid.platform.smarter.HospitalRepository;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.UUID;
import java.util.stream.Collectors;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class MedicalHandoverService {
    private final MedicalHandoverRepository medicalHandovers;
    private final IncidentRepository incidents;
    private final HospitalRepository hospitals;
    private final UserAccountRepository users;
    private final OrganizationAccessGuard orgGuard;
    private final AuditService audit;
    private final EmergencyNotificationService emergencyNotifications;

    @Autowired
    public MedicalHandoverService(
            MedicalHandoverRepository medicalHandovers,
            IncidentRepository incidents,
            HospitalRepository hospitals,
            UserAccountRepository users,
            OrganizationAccessGuard orgGuard,
            AuditService audit,
            EmergencyNotificationService emergencyNotifications
    ) {
        this.medicalHandovers = medicalHandovers;
        this.incidents = incidents;
        this.hospitals = hospitals;
        this.users = users;
        this.orgGuard = orgGuard;
        this.audit = audit;
        this.emergencyNotifications = emergencyNotifications;
    }

    @Transactional
    public HealthcareDtos.MedicalHandoverResponse createHandover(
            UUID emsResponderId,
            HealthcareDtos.CreateHandoverRequest req
    ) {
        Incident incident = incidents != null
                ? incidents.findById(req.incidentId()).orElse(null)
                : null;
        if (incidents != null && incident == null) {
            throw new ApiException(HttpStatus.NOT_FOUND, "INCIDENT_NOT_FOUND", "Incident was not found");
        }
        if (hospitals != null && !hospitals.existsById(req.receivingHospitalId())) {
            throw new ApiException(HttpStatus.NOT_FOUND, "HOSPITAL_NOT_FOUND", "Receiving hospital was not found");
        }

        MedicalHandover handover = new MedicalHandover(
                req.incidentId(),
                emsResponderId,
                req.receivingHospitalId(),
                req.triageSummary(),
                req.vitalSigns(),
                req.interventionsAdministered(),
                req.allergyAlerts(),
                req.medicationNotes()
        );
        if (incident != null && incident.getAssignedDoctorId() != null) {
            handover.setAssignedDoctorId(incident.getAssignedDoctorId());
        }
        MedicalHandover saved = medicalHandovers.save(handover);
        audit.record(emsResponderId, "MEDICAL_HANDOVER_CREATED", "MEDICAL_HANDOVER", saved.getId());
        if (emergencyNotifications != null) {
            emergencyNotifications.notifyHandoverCreated(saved, incident);
        }
        return enrichHandover(saved);
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.MedicalHandoverResponse> pendingHandovers(Authentication auth) {
        UUID actorId = orgGuard.userId(auth);
        List<MedicalHandover> list;
        if (orgGuard.isAdmin(auth) || orgGuard.hasRole(auth, "EMS")) {
            list = medicalHandovers.findByHandoverStatusOrderByCreatedAtDesc("TRANSFERRED");
        } else if (orgGuard.hasRole(auth, "HOSPITAL")) {
            UUID hospitalId = orgGuard.requireVerifiedHospitalId(actorId);
            list = medicalHandovers.findByReceivingHospitalIdAndHandoverStatusOrderByCreatedAtDesc(hospitalId, "TRANSFERRED");
        } else if (orgGuard.hasRole(auth, "DOCTOR")) {
            list = medicalHandovers.findByHandoverStatusOrderByCreatedAtDesc("TRANSFERRED").stream()
                    .filter(h -> isDoctorAssignedToHandover(actorId, h))
                    .toList();
        } else {
            list = List.of();
        }
        return enrichHandovers(list);
    }

    @Transactional(readOnly = true)
    public HealthcareDtos.MedicalHandoverResponse getHandover(Authentication auth, UUID handoverId) {
        MedicalHandover handover = findHandover(handoverId);
        assertHandoverReadAccess(auth, handover);
        return enrichHandover(handover);
    }

    @Transactional(readOnly = true)
    public HealthcareDtos.MedicalHandoverResponse getHandoverByIncident(Authentication auth, UUID incidentId) {
        MedicalHandover handover = medicalHandovers.findFirstByIncidentIdOrderByCreatedAtDesc(incidentId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "HANDOVER_NOT_FOUND",
                        "No handover found for this incident"));
        assertHandoverReadAccess(auth, handover);
        return enrichHandover(handover);
    }

    @Transactional
    public HealthcareDtos.MedicalHandoverResponse acknowledgeHandover(
            Authentication auth,
            UUID handoverId,
            String receivingStaffName
    ) {
        UUID actorId = orgGuard.userId(auth);
        MedicalHandover handover = findHandover(handoverId);

        if (!orgGuard.isAdmin(auth)) {
            if (orgGuard.hasRole(auth, "HOSPITAL")) {
                orgGuard.assertHospitalAccess(auth, handover.getReceivingHospitalId());
            } else if (orgGuard.hasRole(auth, "DOCTOR")) {
                if (!isDoctorAssignedToHandover(actorId, handover)) {
                    throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED",
                            "You are not assigned to this handover or incident");
                }
            } else {
                throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED",
                        "Hospital or assigned physician authorization required");
            }
        }

        if (!"TRANSFERRED".equalsIgnoreCase(handover.getHandoverStatus())) {
            throw new ApiException(HttpStatus.CONFLICT, "INVALID_STATUS_TRANSITION",
                    "Only TRANSFERRED handovers can be acknowledged (current: " + handover.getHandoverStatus() + ")");
        }

        handover.acknowledge(receivingStaffName.trim());
        handover.setAcknowledgedBy(actorId);
        MedicalHandover saved = medicalHandovers.save(handover);
        audit.record(actorId, "MEDICAL_HANDOVER_ACKNOWLEDGED", "MEDICAL_HANDOVER", saved.getId());
        if (emergencyNotifications != null) {
            emergencyNotifications.notifyHandoverAcknowledged(saved, actorId);
        }
        return enrichHandover(saved);
    }

    private void assertHandoverReadAccess(Authentication auth, MedicalHandover handover) {
        if (orgGuard.isAdmin(auth) || orgGuard.hasRole(auth, "EMS")) {
            return;
        }
        UUID actorId = orgGuard.userId(auth);
        if (orgGuard.hasRole(auth, "HOSPITAL")) {
            orgGuard.assertHospitalAccess(auth, handover.getReceivingHospitalId());
            return;
        }
        if (orgGuard.hasRole(auth, "DOCTOR") && isDoctorAssignedToHandover(actorId, handover)) {
            return;
        }
        throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED",
                "You are not authorized to access this medical handover");
    }

    private boolean isDoctorAssignedToHandover(UUID doctorId, MedicalHandover handover) {
        if (doctorId.equals(handover.getAssignedDoctorId())) {
            return true;
        }
        return incidents != null && incidents.existsByIdAndAssignedDoctorId(handover.getIncidentId(), doctorId);
    }

    private MedicalHandover findHandover(UUID handoverId) {
        return medicalHandovers.findById(handoverId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "HANDOVER_NOT_FOUND",
                        "Medical handover was not found"));
    }

    private HealthcareDtos.MedicalHandoverResponse enrichHandover(MedicalHandover handover) {
        return enrichHandovers(List.of(handover)).get(0);
    }

    private List<HealthcareDtos.MedicalHandoverResponse> enrichHandovers(List<MedicalHandover> list) {
        if (list.isEmpty()) return List.of();
        Collection<UUID> hospIds = list.stream().map(MedicalHandover::getReceivingHospitalId).filter(Objects::nonNull).distinct().toList();
        Map<UUID, String> hospNames = (hospitals != null && !hospIds.isEmpty())
                ? hospitals.findAllById(hospIds).stream().collect(Collectors.toMap(Hospital::getId, Hospital::getName, (a, b) -> a))
                : Map.of();

        Collection<UUID> emsIds = list.stream().map(MedicalHandover::getEmsResponderId).filter(Objects::nonNull).distinct().toList();
        Map<UUID, String> emsNames = (users != null && !emsIds.isEmpty())
                ? users.findAllById(emsIds).stream().collect(Collectors.toMap(UserAccount::getId, UserAccount::getDisplayName, (a, b) -> a))
                : Map.of();

        return list.stream().map(h -> new HealthcareDtos.MedicalHandoverResponse(
                h.getId(), h.getIncidentId(), h.getEmsResponderId(), h.getReceivingHospitalId(),
                h.getReceivingStaffName(), h.getTriageSummary(), h.getVitalSigns(),
                h.getInterventionsAdministered(), h.getAllergyAlerts(), h.getMedicationNotes(),
                h.getHandoverStatus(), h.getTransferredAt(), h.getAcknowledgedAt(),
                h.getAcknowledgedBy(), h.getAssignedDoctorId(), h.getHandoverNotes(), h.getCreatedAt(),
                hospNames.get(h.getReceivingHospitalId()),
                emsNames.get(h.getEmsResponderId())
        )).toList();
    }
}
