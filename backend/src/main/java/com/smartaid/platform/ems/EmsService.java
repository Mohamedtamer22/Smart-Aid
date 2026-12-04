package com.smartaid.platform.ems;

import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.auth.Role;
import com.smartaid.platform.auth.UserAccount;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.exception.ApiException;
import com.smartaid.platform.healthcare.OrganizationAccessGuard;
import com.smartaid.platform.incident.EmergencyNotificationService;
import com.smartaid.platform.incident.Incident;
import com.smartaid.platform.incident.IncidentDtos;
import com.smartaid.platform.incident.IncidentRepository;
import com.smartaid.platform.incident.IncidentService;
import com.smartaid.platform.incident.IncidentStatus;
import com.smartaid.platform.incident.IncidentStatusHistory;
import com.smartaid.platform.incident.IncidentStatusHistoryRepository;
import com.smartaid.platform.resource.Ambulance;
import com.smartaid.platform.resource.AmbulanceRepository;
import com.smartaid.platform.resource.AmbulanceTracking;
import com.smartaid.platform.resource.AmbulanceTrackingRepository;
import com.smartaid.platform.smarter.Hospital;
import com.smartaid.platform.smarter.HospitalRepository;
import com.smartaid.platform.volunteer.EmergencyResponse;
import com.smartaid.platform.volunteer.EmergencyResponseRepository;
import com.smartaid.platform.volunteer.MissionStatus;
import com.smartaid.platform.volunteer.SmartDispatchService;
import com.smartaid.platform.volunteer.VolunteerCertificationRepository;
import com.smartaid.platform.volunteer.VolunteerProfile;
import com.smartaid.platform.volunteer.VolunteerProfileRepository;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class EmsService {
    private static final double DEVELOPMENT_SPEED_KM_PER_MINUTE = 0.5;
    private static final double AMBULANCE_SPEED_KM_PER_MINUTE = 0.65;

    private final IncidentRepository incidents;
    private final IncidentStatusHistoryRepository history;
    private final IncidentService incidentService;
    private final EmergencyResponseRepository responses;
    private final VolunteerProfileRepository profiles;
    private final VolunteerCertificationRepository certifications;
    private final AuditService audit;
    private final AmbulanceRepository ambulances;
    private final AmbulanceTrackingRepository ambulanceTracking;
    private final HospitalRepository hospitals;
    private final UserAccountRepository users;
    private final OrganizationAccessGuard orgGuard;
    private final EmergencyNotificationService emergencyNotifications;

    public EmsService(
            IncidentRepository incidents,
            IncidentStatusHistoryRepository history,
            IncidentService incidentService,
            EmergencyResponseRepository responses,
            VolunteerProfileRepository profiles,
            VolunteerCertificationRepository certifications,
            AuditService audit
    ) {
        this(incidents, history, incidentService, responses, profiles, certifications, audit,
                null, null, null, null, null, null);
    }

    @Autowired
    public EmsService(
            IncidentRepository incidents,
            IncidentStatusHistoryRepository history,
            IncidentService incidentService,
            EmergencyResponseRepository responses,
            VolunteerProfileRepository profiles,
            VolunteerCertificationRepository certifications,
            AuditService audit,
            AmbulanceRepository ambulances,
            AmbulanceTrackingRepository ambulanceTracking,
            HospitalRepository hospitals,
            UserAccountRepository users,
            OrganizationAccessGuard orgGuard,
            EmergencyNotificationService emergencyNotifications
    ) {
        this.incidents = incidents;
        this.history = history;
        this.incidentService = incidentService;
        this.responses = responses;
        this.profiles = profiles;
        this.certifications = certifications;
        this.audit = audit;
        this.ambulances = ambulances;
        this.ambulanceTracking = ambulanceTracking;
        this.hospitals = hospitals;
        this.users = users;
        this.orgGuard = orgGuard;
        this.emergencyNotifications = emergencyNotifications;
    }

    @Transactional(readOnly = true)
    public EmsDtos.DashboardResponse dashboard() {
        List<Incident> active = incidents.findByStatusInOrderByCreatedAtDesc(Arrays.stream(IncidentStatus.values())
                .filter(status -> !status.isTerminal()).toList());
        int critical = (int) active.stream().filter(incident -> "CRITICAL".equals(incident.getPriority())).count();
        return new EmsDtos.DashboardResponse(active.size(), critical, active.stream().map(this::toSummary).toList());
    }

    @Transactional(readOnly = true)
    public EmsDtos.IncidentDetail incident(UUID incidentId) {
        Incident incident = incidents.findById(incidentId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "INCIDENT_NOT_FOUND", "Incident was not found"));
        List<EmsDtos.TimelineEvent> timeline = history.findByIncidentIdOrderByCreatedAtAsc(incidentId).stream()
                .map(event -> new EmsDtos.TimelineEvent(event.getFromStatus() == null ? null : event.getFromStatus().name(),
                        event.getToStatus().name(), event.getReason(), event.getCreatedAt()))
                .toList();
        List<EmergencyResponse> assigned = responses.findAllByIncidentId(incidentId);
        List<IncidentDtos.IncidentResponderSummary> responderList =
                incidentService.summarizeResponders(assigned, !incident.getStatus().isTerminal());
        return new EmsDtos.IncidentDetail(toSummary(incident), incident.getNotes(), timeline, responderList);
    }

    @Transactional
    public EmsDtos.IncidentDetail assign(UUID emsUserId, UUID incidentId) {
        Incident incident = incidents.findByIdForUpdate(incidentId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "INCIDENT_NOT_FOUND", "Incident was not found"));
        incidentService.assignEms(incident, emsUserId);
        return incident(incidentId);
    }

    @Transactional
    public EmsDtos.IncidentDetail assignResponders(UUID emsUserId, UUID incidentId, EmsDtos.AssignRespondersRequest request) {
        long distinctVolunteers = request.responders().stream()
                .map(EmsDtos.ResponderAssignmentItem::volunteerId)
                .distinct()
                .count();
        if (distinctVolunteers != request.responders().size()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "DUPLICATE_VOLUNTEER_IN_REQUEST",
                    "Each responder in the assignment request must be unique");
        }

        Incident incident = incidents.findByIdForUpdate(incidentId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "INCIDENT_NOT_FOUND", "Incident was not found"));

        if (incident.getStatus() == IncidentStatus.NEW
                || incident.getStatus() == IncidentStatus.AT_HOSPITAL
                || incident.getStatus().isTerminal()) {
            throw new ApiException(HttpStatus.CONFLICT, "INCIDENT_UNAVAILABLE",
                    "This incident is not available for responder assignment");
        }

        List<MissionStatus> activeMissionStatuses = List.of(MissionStatus.ACCEPTED, MissionStatus.ARRIVED);
        long existingActive = responses.countByIncidentIdAndResponseStatusIn(incidentId, activeMissionStatuses);
        if (existingActive + request.responders().size() > 3) {
            throw new ApiException(HttpStatus.CONFLICT, "MAX_RESPONDERS_ASSIGNED",
                    "Maximum 3 active responders can be assigned to an incident");
        }

        Map<UUID, VolunteerProfile> lockedProfiles = new HashMap<>();
        request.responders().stream()
                .map(EmsDtos.ResponderAssignmentItem::volunteerId)
                .distinct()
                .sorted()
                .forEach(vid -> lockedProfiles.put(vid, profiles.findByIdForUpdate(vid)
                        .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "VOLUNTEER_PROFILE_NOT_FOUND",
                                "Volunteer profile was not found"))));

        Instant now = Instant.now();
        List<UUID> assignedIds = new ArrayList<>();
        for (int idx = 0; idx < request.responders().size(); idx++) {
            EmsDtos.ResponderAssignmentItem item = request.responders().get(idx);
            UUID volunteerId = item.volunteerId();

            VolunteerProfile profile = lockedProfiles.get(volunteerId);

            if (!profile.isVerified() || !profile.isAvailable()
                    || profile.getLatitude() == null || profile.getLongitude() == null
                    || !certifications.hasValidCertification(volunteerId, now)) {
                throw new ApiException(HttpStatus.CONFLICT, "VOLUNTEER_NOT_READY",
                        "Volunteer must be verified, available, certified, and have a live location");
            }

            if (responses.existsByIncidentIdAndVolunteerId(incidentId, volunteerId)) {
                throw new ApiException(HttpStatus.CONFLICT, "VOLUNTEER_ALREADY_ASSIGNED",
                        "Volunteer is already assigned to this incident");
            }

            if (responses.findFirstByVolunteerIdAndResponseStatusInOrderByCreatedAtDesc(volunteerId, activeMissionStatuses).isPresent()) {
                throw new ApiException(HttpStatus.CONFLICT, "ACTIVE_MISSION",
                        "Volunteer already has an active mission on another incident");
            }

            int eta = Math.max(1, (int) Math.ceil(SmartDispatchService.haversineKm(
                    profile.getLatitude(), profile.getLongitude(),
                    incident.getLatitude(), incident.getLongitude()) / DEVELOPMENT_SPEED_KM_PER_MINUTE));

            long slot = existingActive + idx;
            String defaultTask = slot == 0 ? "PRIMARY_RESPONSE" : (slot == 1 ? "TRIAGE_CPR_SUPPORT" : "AED_CROWD_CONTROL");
            String taskType = (item.taskType() != null && !item.taskType().isBlank())
                    ? item.taskType().trim().toUpperCase(Locale.ROOT)
                    : defaultTask;
            String taskNotes = (item.taskNotes() != null && !item.taskNotes().isBlank())
                    ? item.taskNotes().trim()
                    : "EMS assigned task: " + taskType;

            responses.save(new EmergencyResponse(incidentId, volunteerId, eta, taskType, taskNotes));
            assignedIds.add(volunteerId);
        }

        if (incident.getStatus() == IncidentStatus.SEARCHING) {
            incidentService.assignResponder(incident, request.responders().get(0).volunteerId());
        } else {
            incidentService.broadcastUpdate(incident);
        }

        if (emergencyNotifications != null) {
            emergencyNotifications.notifyVolunteerAccepted(incident, emsUserId, assignedIds);
        }

        audit.record(emsUserId, "EMS_RESPONDERS_ASSIGNED", "INCIDENT", incidentId,
                Map.of("count", request.responders().size()));

        return incident(incidentId);
    }

    @Transactional
    public EmsDtos.IncidentDetail assignAmbulance(UUID actorId, UUID incidentId, EmsDtos.AssignAmbulanceRequest request) {
        Incident incident = incidents.findByIdForUpdate(incidentId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "INCIDENT_NOT_FOUND", "Incident was not found"));

        IncidentStatus current = incident.getStatus();
        if (current == IncidentStatus.NEW || current == IncidentStatus.AT_HOSPITAL || current.isTerminal()) {
            throw new ApiException(HttpStatus.CONFLICT, "INCIDENT_UNAVAILABLE",
                    "Ambulance cannot be assigned at incident status " + current);
        }

        Ambulance ambulance = ambulances.findById(request.ambulanceId())
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "AMBULANCE_NOT_FOUND", "Ambulance was not found"));

        boolean alreadyAssignedToThisIncident = ambulance.getId().equals(incident.getAssignedAmbulanceId());
        if (!"AVAILABLE".equalsIgnoreCase(ambulance.getStatus()) && !alreadyAssignedToThisIncident) {
            throw new ApiException(HttpStatus.CONFLICT, "AMBULANCE_UNAVAILABLE",
                    "Ambulance " + ambulance.getCallSign() + " is not currently AVAILABLE");
        }

        UUID previousAmbulanceId = incident.getAssignedAmbulanceId();
        if (previousAmbulanceId != null && !previousAmbulanceId.equals(ambulance.getId())) {
            ambulances.findById(previousAmbulanceId).ifPresent(prev -> {
                prev.setStatus("AVAILABLE");
                prev.setUpdatedAt(Instant.now());
                ambulances.save(prev);
            });
        }

        ambulance.setStatus("ASSIGNED");
        ambulance.setUpdatedAt(Instant.now());
        ambulances.save(ambulance);
        if (ambulanceTracking != null && ambulance.getLatitude() != null && ambulance.getLongitude() != null) {
            ambulanceTracking.save(new AmbulanceTracking(ambulance.getId(), ambulance.getLatitude(), ambulance.getLongitude()));
        }

        int etaMinutes = request.etaMinutes() != null ? request.etaMinutes() : estimateAmbulanceEta(
                ambulance.getLatitude(), ambulance.getLongitude(), incident.getLatitude(), incident.getLongitude());

        incident.setAssignedAmbulanceId(ambulance.getId());
        incident.setEtaToSceneMinutes(etaMinutes);

        if (current == IncidentStatus.SEARCHING
                || current == IncidentStatus.RESPONDER_ASSIGNED
                || current == IncidentStatus.EMS_ASSIGNED) {
            incidentService.recordTransition(
                    incident,
                    IncidentStatus.AMBULANCE_ASSIGNED,
                    actorId,
                    "Assigned ambulance " + ambulance.getCallSign() + " (ETA ~" + etaMinutes + " min)"
            );
        } else {
            history.save(new IncidentStatusHistory(
                    incident.getId(), current, current, actorId,
                    "Updated ambulance assignment to " + ambulance.getCallSign() + " (ETA ~" + etaMinutes + " min)"
            ));
            incidents.save(incident);
            incidentService.broadcastUpdate(incident);
        }

        if (emergencyNotifications != null) {
            emergencyNotifications.notifyAmbulanceAssigned(incident, actorId, ambulance.getCallSign(), etaMinutes);
        }

        audit.record(actorId, "AMBULANCE_ASSIGNED", "INCIDENT", incidentId,
                Map.of("ambulanceId", ambulance.getId().toString(), "callSign", ambulance.getCallSign(), "etaMinutes", etaMinutes));
        return incident(incidentId);
    }

    @Transactional
    public EmsDtos.IncidentDetail selectHospital(UUID actorId, UUID incidentId, EmsDtos.SelectHospitalRequest request) {
        Incident incident = incidents.findByIdForUpdate(incidentId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "INCIDENT_NOT_FOUND", "Incident was not found"));

        IncidentStatus current = incident.getStatus();
        boolean needsIntermediateEmsAssign = current == IncidentStatus.SEARCHING
                || current == IncidentStatus.RESPONDER_ASSIGNED;
        boolean canTransition = needsIntermediateEmsAssign
                || current == IncidentStatus.EMS_ASSIGNED
                || current == IncidentStatus.AMBULANCE_ASSIGNED
                || current == IncidentStatus.IN_TRANSIT;
        boolean alreadyHospitalSelected = current == IncidentStatus.HOSPITAL_SELECTED;

        if (!canTransition && !alreadyHospitalSelected) {
            throw new ApiException(HttpStatus.CONFLICT, "INVALID_STATUS_TRANSITION",
                    "Hospital cannot be selected when incident is in status " + current);
        }

        Hospital hospital = hospitals.findById(request.hospitalId())
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "HOSPITAL_NOT_FOUND", "Hospital was not found"));
        if (!hospital.isVerified()) {
            throw new ApiException(HttpStatus.CONFLICT, "HOSPITAL_NOT_VERIFIED", "Target hospital is not verified");
        }

        int etaMinutes = request.etaMinutes() != null ? request.etaMinutes() : estimateAmbulanceEta(
                incident.getLatitude(), incident.getLongitude(), hospital.getLatitude(), hospital.getLongitude());
        String reason = request.reason() != null && !request.reason().isBlank()
                ? request.reason().trim()
                : "Receiving hospital selected: " + hospital.getName();

        incident.setAssignedHospitalId(hospital.getId());
        incident.setEtaToHospitalMinutes(etaMinutes);

        if (needsIntermediateEmsAssign) {
            incidentService.recordTransition(
                    incident,
                    IncidentStatus.EMS_ASSIGNED,
                    actorId,
                    "EMS hospital selection initiated"
            );
            incidentService.recordTransition(incident, IncidentStatus.HOSPITAL_SELECTED, actorId, reason);
        } else if (canTransition) {
            incidentService.recordTransition(incident, IncidentStatus.HOSPITAL_SELECTED, actorId, reason);
        } else {
            history.save(new IncidentStatusHistory(incident.getId(), current, current, actorId, reason));
            incidents.save(incident);
            incidentService.broadcastUpdate(incident);
        }

        if (emergencyNotifications != null) {
            emergencyNotifications.notifyHospitalAssigned(incident, actorId, hospital.getId(), hospital.getName(), etaMinutes);
        }

        audit.record(actorId, "HOSPITAL_SELECTED", "INCIDENT", incidentId,
                Map.of("hospitalId", hospital.getId().toString(), "etaMinutes", etaMinutes));
        return incident(incidentId);
    }

    @Transactional
    public EmsDtos.IncidentDetail assignDoctor(Authentication auth, UUID incidentId, EmsDtos.AssignDoctorRequest request) {
        UUID actorId = (UUID) auth.getPrincipal();
        Incident incident = incidents.findByIdForUpdate(incidentId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "INCIDENT_NOT_FOUND", "Incident was not found"));

        if (incident.getStatus().isTerminal()) {
            throw new ApiException(HttpStatus.CONFLICT, "INCIDENT_UNAVAILABLE", "Cannot assign a doctor to a closed incident");
        }

        if (orgGuard != null && orgGuard.hasRole(auth, "HOSPITAL") && !orgGuard.isAdmin(auth) && !orgGuard.hasRole(auth, "EMS")) {
            UUID ownHospitalId = orgGuard.requireVerifiedHospitalId(actorId);
            if (incident.getAssignedHospitalId() != null && !ownHospitalId.equals(incident.getAssignedHospitalId())) {
                throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED",
                        "You can only assign a doctor to incidents routed to your verified hospital");
            }
            if (incident.getAssignedHospitalId() == null) {
                incident.setAssignedHospitalId(ownHospitalId);
            }
        }

        UserAccount doctor = users.findById(request.doctorUserId())
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "DOCTOR_NOT_FOUND", "Doctor user account was not found"));
        boolean hasDoctorRole = doctor.getRoles().stream().map(Role::getCode).anyMatch("DOCTOR"::equals);
        if (!doctor.isEnabled() || !hasDoctorRole) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_DOCTOR", "Target account is not an active DOCTOR");
        }

        incident.setAssignedDoctorId(doctor.getId());
        String note = request.notes() != null && !request.notes().isBlank()
                ? request.notes().trim()
                : "On-duty physician assigned: " + doctor.getDisplayName();
        history.save(new IncidentStatusHistory(incident.getId(), incident.getStatus(), incident.getStatus(), actorId, note));
        incidents.save(incident);
        incidentService.broadcastUpdate(incident);

        if (emergencyNotifications != null) {
            emergencyNotifications.notifyDoctorAssigned(incident, actorId, doctor.getId());
        }

        audit.record(actorId, "DOCTOR_ASSIGNED", "INCIDENT", incidentId,
                Map.of("doctorUserId", doctor.getId().toString()));
        return incident(incidentId);
    }

    private int estimateAmbulanceEta(Double fromLat, Double fromLon, double toLat, double toLon) {
        if (fromLat == null || fromLon == null) {
            return 8;
        }
        return Math.max(1, (int) Math.ceil(
                SmartDispatchService.haversineKm(fromLat, fromLon, toLat, toLon) / AMBULANCE_SPEED_KM_PER_MINUTE));
    }

    private EmsDtos.IncidentSummary toSummary(Incident incident) {
        return new EmsDtos.IncidentSummary(
                incident.getId().toString(),
                incident.getEmergencyType().getCode(),
                incident.getStatus().name(),
                incident.getPriority(),
                new IncidentDtos.Location(incident.getLatitude(), incident.getLongitude()),
                incident.getCreatedAt(),
                incident.getTriageTag(),
                incident.getAssignedHospitalId(),
                incident.getAssignedAmbulanceId(),
                incident.getAssignedDoctorId(),
                incident.getEtaToSceneMinutes(),
                incident.getEtaToHospitalMinutes()
        );
    }
}
