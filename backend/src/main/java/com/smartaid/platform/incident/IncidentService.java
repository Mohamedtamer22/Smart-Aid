package com.smartaid.platform.incident;

import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.auth.HospitalPartnerRequestRepository;
import com.smartaid.platform.auth.UserAccount;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.exception.ApiException;
import com.smartaid.platform.notification.NotificationService;
import com.smartaid.platform.notification.NotificationType;
import com.smartaid.platform.triage.TriageAssessment;
import com.smartaid.platform.triage.TriageAssessmentRepository;
import com.smartaid.platform.triage.TriageInput;
import com.smartaid.platform.triage.TriageService;
import com.smartaid.platform.volunteer.EmergencyResponse;
import com.smartaid.platform.volunteer.EmergencyResponseRepository;
import com.smartaid.platform.volunteer.VolunteerProfile;
import com.smartaid.platform.volunteer.VolunteerProfileRepository;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class IncidentService {
    private final IncidentRepository incidents;
    private final EmergencyTypeRepository emergencyTypes;
    private final IncidentStatusHistoryRepository history;
    private final TriageAssessmentRepository triageAssessments;
    private final TriageService triage;
    private final AuditService audit;
    private final SimpMessagingTemplate websocket;
    private final NotificationService notifications;
    private final IncidentIdempotencyKeyRepository idempotencyKeys;
    private final EmergencyResponseRepository responses;
    private final UserAccountRepository users;
    private final VolunteerProfileRepository volunteerProfiles;
    private final EmergencyNotificationService emergencyNotifications;
    private final HospitalPartnerRequestRepository hospitalPartnerRequests;

    public IncidentService(
            IncidentRepository incidents,
            EmergencyTypeRepository emergencyTypes,
            IncidentStatusHistoryRepository history,
            TriageAssessmentRepository triageAssessments,
            TriageService triage,
            AuditService audit,
            SimpMessagingTemplate websocket,
            NotificationService notifications,
            IncidentIdempotencyKeyRepository idempotencyKeys,
            EmergencyResponseRepository responses,
            UserAccountRepository users,
            VolunteerProfileRepository volunteerProfiles
    ) {
        this(incidents, emergencyTypes, history, triageAssessments, triage, audit, websocket, notifications,
                idempotencyKeys, responses, users, volunteerProfiles, null, null);
    }

    @Autowired
    public IncidentService(
            IncidentRepository incidents,
            EmergencyTypeRepository emergencyTypes,
            IncidentStatusHistoryRepository history,
            TriageAssessmentRepository triageAssessments,
            TriageService triage,
            AuditService audit,
            SimpMessagingTemplate websocket,
            NotificationService notifications,
            IncidentIdempotencyKeyRepository idempotencyKeys,
            EmergencyResponseRepository responses,
            UserAccountRepository users,
            VolunteerProfileRepository volunteerProfiles,
            EmergencyNotificationService emergencyNotifications,
            HospitalPartnerRequestRepository hospitalPartnerRequests
    ) {
        this.incidents = incidents;
        this.emergencyTypes = emergencyTypes;
        this.history = history;
        this.triageAssessments = triageAssessments;
        this.triage = triage;
        this.audit = audit;
        this.websocket = websocket;
        this.notifications = notifications;
        this.idempotencyKeys = idempotencyKeys;
        this.responses = responses;
        this.users = users;
        this.volunteerProfiles = volunteerProfiles;
        this.emergencyNotifications = emergencyNotifications;
        this.hospitalPartnerRequests = hospitalPartnerRequests;
    }

    @Transactional
    public IncidentDtos.IncidentResponse createManual(UUID reporterId, IncidentDtos.CreateIncidentRequest request) {
        return createManual(reporterId, request, null);
    }

    @Transactional
    public IncidentDtos.IncidentResponse createManual(UUID reporterId, IncidentDtos.CreateIncidentRequest request, String idempotencyKey) {
        String key;
        try {
            key = IncidentRequestFingerprint.validatedKey(idempotencyKey);
        } catch (IllegalArgumentException invalid) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_IDEMPOTENCY_KEY", invalid.getMessage());
        }
        String fingerprint = key == null ? null : IncidentRequestFingerprint.forRequest(request);
        if (key != null) {
            idempotencyKeys.lockForRequest(reporterId, key);
            java.util.Optional<IncidentIdempotencyKey> prior = idempotencyKeys.findByReporterIdAndRequestKey(reporterId, key);
            if (prior.isPresent()) {
                if (!prior.get().matchesFingerprint(fingerprint)) {
                    throw new ApiException(HttpStatus.CONFLICT, "IDEMPOTENCY_KEY_REUSED",
                            "This idempotency key was already used for a different emergency request");
                }
                return toResponse(find(prior.get().getIncidentId()));
            }
        }
        TriageInput triageInput = request.triage() == null ? new TriageInput(null, null, null, null, null, null) : request.triage();
        TriageService.TriageResult triageResult = triage.summarize(triageInput);
        EmergencyType type = emergencyTypes.findByCode(request.emergencyType().trim().toUpperCase())
                .orElseThrow(() -> new ApiException(HttpStatus.BAD_REQUEST, "UNKNOWN_EMERGENCY_TYPE", "Emergency type is not supported"));
        Incident incident = incidents.save(new Incident(reporterId, type, request.location().latitude(), request.location().longitude(), request.notes(), triageResult.priority()));
        if (key != null) idempotencyKeys.save(new IncidentIdempotencyKey(reporterId, key, fingerprint, incident.getId()));
        history.save(new IncidentStatusHistory(incident.getId(), null, IncidentStatus.NEW, reporterId, "Manual emergency created"));
        triageAssessments.save(new TriageAssessment(incident.getId(), triageInput, triageResult.summary()));
        transitionInternal(incident, IncidentStatus.SEARCHING, reporterId, "Starting responder search", false);

        if (emergencyNotifications != null) {
            emergencyNotifications.notifySosCreated(incident, reporterId);
        } else {
            notifications.create(reporterId, NotificationType.EMERGENCY_ALERT);
        }

        audit.record(reporterId, "INCIDENT_CREATED", "INCIDENT", incident.getId());
        return toResponse(incident);
    }

    @Transactional(readOnly = true)
    public List<IncidentDtos.IncidentResponse> mine(UUID userId) {
        return incidents.findByReporterIdOrderByCreatedAtDesc(userId).stream().map(this::toResponse).toList();
    }

    @Transactional(readOnly = true)
    public IncidentDtos.IncidentDetailResponse detail(UUID actorId, boolean canCoordinate, UUID incidentId) {
        Incident incident = find(incidentId);
        List<EmergencyResponse> assigned = responses.findAllByIncidentId(incidentId);
        boolean isReporter = incident.getReporterId().equals(actorId);
        boolean isAssignedVolunteer = assigned.stream().anyMatch(r -> r.getVolunteerId().equals(actorId));
        boolean isAssignedDoctor = incident.getAssignedDoctorId() != null && incident.getAssignedDoctorId().equals(actorId);
        boolean isAssignedHospital = hospitalPartnerRequests != null
                && incident.getAssignedHospitalId() != null
                && hospitalPartnerRequests.existsByUserIdAndHospitalIdAndStatus(actorId, incident.getAssignedHospitalId(), "APPROVED");
        if (!canCoordinate && !isReporter && !isAssignedVolunteer && !isAssignedDoctor && !isAssignedHospital) {
            throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "You are not allowed to view this incident");
        }
        boolean hasActiveVolunteerAccess = assigned.stream()
                .anyMatch(r -> r.getVolunteerId().equals(actorId) && r.getResponseStatus().isActive());
        boolean includeActiveCoords = !incident.getStatus().isTerminal()
                && (canCoordinate || isReporter || hasActiveVolunteerAccess || isAssignedDoctor || isAssignedHospital);
        List<IncidentDtos.TimelineEvent> timeline = history.findByIncidentIdOrderByCreatedAtAsc(incidentId).stream()
                .map(event -> new IncidentDtos.TimelineEvent(event.getToStatus().name(), event.getReason(), event.getCreatedAt())).toList();
        return new IncidentDtos.IncidentDetailResponse(toResponse(incident), timeline, summarizeResponders(assigned, includeActiveCoords));
    }

    @Transactional(readOnly = true)
    public List<IncidentDtos.IncidentResponderSummary> summarizeResponders(List<EmergencyResponse> assigned, boolean includeActiveCoords) {
        if (assigned == null || assigned.isEmpty()) {
            return List.of();
        }
        Set<UUID> volunteerIds = assigned.stream().map(EmergencyResponse::getVolunteerId).collect(Collectors.toSet());
        Map<UUID, UserAccount> userMap = new HashMap<>();
        users.findAllById(volunteerIds).forEach(u -> userMap.put(u.getId(), u));
        Map<UUID, VolunteerProfile> profileMap = new HashMap<>();
        if (includeActiveCoords) {
            volunteerProfiles.findAllById(volunteerIds).forEach(vp -> profileMap.put(vp.getUserId(), vp));
        }
        return assigned.stream().map(r -> {
            UserAccount account = userMap.get(r.getVolunteerId());
            String displayName = account != null ? account.getDisplayName() : "Verified Volunteer";
            boolean exposeCoords = includeActiveCoords && r.getResponseStatus().isActive();
            VolunteerProfile vp = exposeCoords ? profileMap.get(r.getVolunteerId()) : null;
            return new IncidentDtos.IncidentResponderSummary(
                    r.getVolunteerId().toString(),
                    displayName,
                    r.getResponseStatus().name(),
                    r.getTaskType(),
                    r.getTaskNotes(),
                    r.getEtaMinutes(),
                    r.getAcceptedAt(),
                    r.getUpdatedAt(),
                    vp != null ? vp.getLatitude() : null,
                    vp != null ? vp.getLongitude() : null
            );
        }).toList();
    }

    @Transactional
    public IncidentDtos.IncidentResponse changeStatus(UUID actorId, boolean canCoordinate, UUID incidentId, IncidentDtos.ChangeStatusRequest request) {
        Incident incident = find(incidentId);
        boolean reporter = incident.getReporterId().equals(actorId);
        boolean ownerCancelling = reporter && request.status() == IncidentStatus.CANCELLED;
        if (!canCoordinate && !ownerCancelling) throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "You are not allowed to perform this action");
        if (ownerCancelling && !incident.getStatus().canBeCancelledByReporter()) {
            throw new ApiException(HttpStatus.CONFLICT, "INCIDENT_CANCELLATION_UNAVAILABLE",
                    "Only an authorized coordinator can cancel an incident after response coordination begins");
        }
        transitionInternal(incident, request.status(), actorId, request.reason(), false);
        if (emergencyNotifications != null) {
            if (request.status() == IncidentStatus.CANCELLED) {
                emergencyNotifications.notifySosCancelled(incident, actorId);
            } else {
                emergencyNotifications.notifyIncidentStatusChanged(incident, actorId, request.status(), request.reason());
            }
        } else if (actorId != null && !actorId.equals(incident.getReporterId())) {
            notifications.create(
                    incident.getReporterId(),
                    NotificationType.STATUS_CHANGED,
                    "Incident update",
                    "Your emergency request is now " + request.status().name().replace('_', ' ').toLowerCase() + "."
            );
        }
        audit.record(actorId, "INCIDENT_STATUS_CHANGED", "INCIDENT", incidentId);
        return toResponse(incident);
    }

    @Transactional(readOnly = true)
    public Incident find(UUID id) {
        return incidents.findById(id).orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "INCIDENT_NOT_FOUND", "Incident was not found"));
    }

    @Transactional
    public void assignResponder(Incident incident, UUID volunteerId) {
        if (incident.getStatus() != IncidentStatus.SEARCHING) {
            throw new ApiException(HttpStatus.CONFLICT, "INCIDENT_UNAVAILABLE", "This incident is no longer available for response");
        }
        transitionInternal(incident, IncidentStatus.RESPONDER_ASSIGNED, volunteerId, "Volunteer accepted emergency response", false);
        audit.record(volunteerId, "RESPONDER_ASSIGNED", "INCIDENT", incident.getId());
    }

    @Transactional
    public void assignEms(Incident incident, UUID emsUserId) {
        if (!incident.getStatus().allowedNext().contains(IncidentStatus.EMS_ASSIGNED)) {
            throw new ApiException(HttpStatus.CONFLICT, "INCIDENT_UNAVAILABLE", "This incident cannot be assigned to EMS at its current status");
        }
        transitionInternal(incident, IncidentStatus.EMS_ASSIGNED, emsUserId, "EMS coordination started", false);
        if (emergencyNotifications != null) {
            emergencyNotifications.notifyEmsAssigned(incident, emsUserId);
        } else if (emsUserId != null && !emsUserId.equals(incident.getReporterId())) {
            notifications.create(
                    incident.getReporterId(),
                    NotificationType.STATUS_CHANGED,
                    "Incident update",
                    "Your emergency request is now ems assigned."
            );
        }
        audit.record(emsUserId, "EMS_ASSIGNED", "INCIDENT", incident.getId());
    }

    @Transactional
    public void recordTransition(Incident incident, IncidentStatus next, UUID actorId, String reason) {
        transitionInternal(incident, next, actorId, reason, false);
    }

    public void broadcastUpdate(Incident incident) {
        publishAfterCommit(incident);
    }

    private void transitionInternal(Incident incident, IncidentStatus next, UUID actorId, String reason, boolean emitLegacyStatus) {
        if (!incident.getStatus().allowedNext().contains(next)) {
            throw new ApiException(HttpStatus.CONFLICT, "INVALID_STATUS_TRANSITION", "This incident status transition is not allowed");
        }

        IncidentStatus previous = incident.getStatus();
        incident.moveTo(next);
        history.save(new IncidentStatusHistory(incident.getId(), previous, next, actorId, reason));

        if (emitLegacyStatus && previous != null && actorId != null && !actorId.equals(incident.getReporterId())) {
            notifications.create(
                    incident.getReporterId(),
                    NotificationType.STATUS_CHANGED,
                    "Incident update",
                    "Your emergency request is now " + next.name().replace('_', ' ').toLowerCase() + "."
            );
        }

        publishAfterCommit(incident);
    }

    /**
     * Push updates only after the transaction commits.
     * This prevents clients from receiving rolled-back incident states.
     */
    private void publishAfterCommit(Incident incident) {
        IncidentDtos.IncidentResponse payload = toResponse(incident);
        String destination = "/topic/incidents/" + incident.getId();

        if (org.springframework.transaction.support.TransactionSynchronizationManager.isSynchronizationActive()) {
            org.springframework.transaction.support.TransactionSynchronizationManager.registerSynchronization(
                    new org.springframework.transaction.support.TransactionSynchronization() {
                        @Override
                        public void afterCommit() {
                            websocket.convertAndSend(destination, payload);
                        }
                    }
            );
        } else {
            websocket.convertAndSend(destination, payload);
        }
    }

    public IncidentDtos.IncidentResponse toResponse(Incident incident) {
        return new IncidentDtos.IncidentResponse(
                incident.getId().toString(),
                incident.getEmergencyType().getCode(),
                incident.getSource(),
                incident.getStatus().name(),
                incident.getPriority(),
                new IncidentDtos.Location(incident.getLatitude(), incident.getLongitude()),
                incident.getNotes(),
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
