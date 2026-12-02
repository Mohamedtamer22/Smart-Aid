package com.smartaid.platform.ems;

import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.exception.ApiException;
import com.smartaid.platform.incident.Incident;
import com.smartaid.platform.incident.IncidentDtos;
import com.smartaid.platform.incident.IncidentRepository;
import com.smartaid.platform.incident.IncidentService;
import com.smartaid.platform.incident.IncidentStatus;
import com.smartaid.platform.incident.IncidentStatusHistoryRepository;
import com.smartaid.platform.volunteer.EmergencyResponse;
import com.smartaid.platform.volunteer.EmergencyResponseRepository;
import com.smartaid.platform.volunteer.MissionStatus;
import com.smartaid.platform.volunteer.SmartDispatchService;
import com.smartaid.platform.volunteer.VolunteerCertificationRepository;
import com.smartaid.platform.volunteer.VolunteerProfile;
import com.smartaid.platform.volunteer.VolunteerProfileRepository;
import java.time.Instant;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class EmsService {
    private static final double DEVELOPMENT_SPEED_KM_PER_MINUTE = 0.5;

    private final IncidentRepository incidents;
    private final IncidentStatusHistoryRepository history;
    private final IncidentService incidentService;
    private final EmergencyResponseRepository responses;
    private final VolunteerProfileRepository profiles;
    private final VolunteerCertificationRepository certifications;
    private final AuditService audit;

    public EmsService(
            IncidentRepository incidents,
            IncidentStatusHistoryRepository history,
            IncidentService incidentService,
            EmergencyResponseRepository responses,
            VolunteerProfileRepository profiles,
            VolunteerCertificationRepository certifications,
            AuditService audit
    ) {
        this.incidents = incidents;
        this.history = history;
        this.incidentService = incidentService;
        this.responses = responses;
        this.profiles = profiles;
        this.certifications = certifications;
        this.audit = audit;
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

        // Pre-lock all distinct volunteer profiles in deterministic UUID order after incident lock
        // to serialize concurrent multi-responder and self-accept assignments without deadlocks.
        Map<UUID, VolunteerProfile> lockedProfiles = new HashMap<>();
        request.responders().stream()
                .map(EmsDtos.ResponderAssignmentItem::volunteerId)
                .distinct()
                .sorted()
                .forEach(vid -> lockedProfiles.put(vid, profiles.findByIdForUpdate(vid)
                        .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "VOLUNTEER_PROFILE_NOT_FOUND",
                                "Volunteer profile was not found"))));

        Instant now = Instant.now();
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
        }

        if (incident.getStatus() == IncidentStatus.SEARCHING) {
            incidentService.assignResponder(incident, request.responders().get(0).volunteerId());
        } else {
            incidentService.broadcastUpdate(incident);
        }

        audit.record(emsUserId, "EMS_RESPONDERS_ASSIGNED", "INCIDENT", incidentId,
                Map.of("count", request.responders().size()));

        return incident(incidentId);
    }

    private EmsDtos.IncidentSummary toSummary(Incident incident) {
        return new EmsDtos.IncidentSummary(incident.getId().toString(), incident.getEmergencyType().getCode(), incident.getStatus().name(),
                incident.getPriority(), new IncidentDtos.Location(incident.getLatitude(), incident.getLongitude()), incident.getCreatedAt());
    }
}
