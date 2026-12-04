package com.smartaid.platform.disaster;

import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.exception.ApiException;
import com.smartaid.platform.incident.EmergencyNotificationService;
import com.smartaid.platform.incident.Incident;
import com.smartaid.platform.incident.IncidentRepository;
import com.smartaid.platform.incident.IncidentService;
import com.smartaid.platform.incident.IncidentStatus;
import com.smartaid.platform.notification.NotificationService;
import com.smartaid.platform.notification.NotificationType;
import com.smartaid.platform.volunteer.EmergencyResponseRepository;
import com.smartaid.platform.volunteer.MissionStatus;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class DisasterService {
    private static final short SINGLETON_ID = 1;
    private static final Set<String> VALID_TRIAGE_TAGS = Set.of("RED", "YELLOW", "GREEN", "BLACK");
    private static final List<IncidentStatus> ACTIVE_INCIDENT_STATUSES = Arrays.stream(IncidentStatus.values())
            .filter(status -> !status.isTerminal())
            .toList();
    private static final List<MissionStatus> ACTIVE_MISSION_STATUSES = List.of(
            MissionStatus.ACCEPTED,
            MissionStatus.ARRIVED
    );

    private final IncidentRepository incidents;
    private final DisasterModeStateRepository disasterStates;
    private final EmergencyResponseRepository emergencyResponses;
    private final AuditService audit;
    private final NotificationService notifications;
    private final EmergencyNotificationService emergencyNotifications;
    private final IncidentService incidentService;

    public DisasterService(
            IncidentRepository incidents,
            DisasterModeStateRepository disasterStates,
            EmergencyResponseRepository emergencyResponses,
            AuditService audit,
            NotificationService notifications
    ) {
        this(incidents, disasterStates, emergencyResponses, audit, notifications, null, null);
    }

    @Autowired
    public DisasterService(
            IncidentRepository incidents,
            DisasterModeStateRepository disasterStates,
            EmergencyResponseRepository emergencyResponses,
            AuditService audit,
            NotificationService notifications,
            EmergencyNotificationService emergencyNotifications,
            IncidentService incidentService
    ) {
        this.incidents = incidents;
        this.disasterStates = disasterStates;
        this.emergencyResponses = emergencyResponses;
        this.audit = audit;
        this.notifications = notifications;
        this.emergencyNotifications = emergencyNotifications;
        this.incidentService = incidentService;
    }

    @Transactional(readOnly = true)
    public DisasterDtos.DisasterStatus getStatus() {
        DisasterModeState state = loadState();
        long activeCount = incidents.countByStatusIn(ACTIVE_INCIDENT_STATUSES);
        int mobilizedCount = state.isActive()
                ? (int) emergencyResponses.countByResponseStatusIn(ACTIVE_MISSION_STATUSES)
                : 0;
        return toStatus(state, (int) activeCount, mobilizedCount);
    }

    @Transactional
    public DisasterDtos.DisasterStatus activate(UUID actorId, DisasterDtos.ActivateDisasterRequest request) {
        DisasterModeState state = loadState();
        state.activate(
                actorId,
                request.disasterType(),
                request.disasterLevel(),
                request.affectedArea(),
                request.centerLat(),
                request.centerLng(),
                request.radiusKm(),
                request.notes()
        );
        DisasterModeState saved = disasterStates.save(state);

        audit.record(actorId, "DISASTER_MODE_ACTIVATED", "DISASTER", null,
                Map.of("type", saved.getDisasterType(), "level", saved.getDisasterLevel(), "area", saved.getAffectedArea()));

        if (emergencyNotifications != null) {
            emergencyNotifications.notifyDisasterActivated(saved, actorId);
        } else {
            notifications.broadcast(
                    NotificationType.SYSTEM,
                    "DISASTER MODE ACTIVATED: " + saved.getDisasterType(),
                    "Disaster response level " + saved.getDisasterLevel() + " initiated for " + saved.getAffectedArea()
                            + ". Responders follow START triage protocols (prototype simulation)."
            );
        }

        long activeCount = incidents.countByStatusIn(ACTIVE_INCIDENT_STATUSES);
        int mobilizedCount = (int) emergencyResponses.countByResponseStatusIn(ACTIVE_MISSION_STATUSES);
        return toStatus(saved, (int) activeCount, mobilizedCount);
    }

    @Transactional
    public DisasterDtos.DisasterStatus deactivate(UUID actorId) {
        DisasterModeState state = loadState();
        state.deactivate();
        DisasterModeState saved = disasterStates.save(state);

        audit.record(actorId, "DISASTER_MODE_DEACTIVATED", "DISASTER", null, Map.of());
        if (emergencyNotifications != null) {
            emergencyNotifications.notifyDisasterDeactivated(saved, actorId);
        } else {
            notifications.broadcast(
                    NotificationType.SYSTEM,
                    "Disaster Mode Deactivated",
                    "Operations returned to standard emergency response protocol."
            );
        }
        long activeCount = incidents.countByStatusIn(ACTIVE_INCIDENT_STATUSES);
        return toStatus(saved, (int) activeCount, 0);
    }

    @Transactional(readOnly = true)
    public DisasterDtos.DisasterOverview getOverview() {
        List<Incident> activeIncidents = incidents.findByStatusInOrderByCreatedAtDesc(ACTIVE_INCIDENT_STATUSES);

        List<UUID> incidentIds = activeIncidents.stream()
                .map(Incident::getId)
                .filter(id -> id != null)
                .toList();
        Map<UUID, Integer> responderCounts = new HashMap<>();
        if (!incidentIds.isEmpty()) {
            for (Object[] row : emergencyResponses.countByIncidentIdsAndResponseStatusIn(incidentIds, ACTIVE_MISSION_STATUSES)) {
                if (row != null && row.length >= 2 && row[0] != null && row[1] != null) {
                    UUID incId = row[0] instanceof UUID u ? u : UUID.fromString(row[0].toString());
                    responderCounts.put(incId, ((Number) row[1]).intValue());
                }
            }
        }

        int red = 0, yellow = 0, green = 0, black = 0;
        List<DisasterDtos.MassCasualtyIncident> list = new ArrayList<>();

        for (Incident inc : activeIncidents) {
            String tag = inc.getTriageTag() != null ? inc.getTriageTag() : inferDefaultTag(inc);
            switch (tag) {
                case "RED" -> red++;
                case "YELLOW" -> yellow++;
                case "GREEN" -> green++;
                case "BLACK" -> black++;
                default -> green++;
            }
            list.add(new DisasterDtos.MassCasualtyIncident(
                    inc.getId(),
                    inc.getEmergencyType().getLabel(),
                    inc.getStatus().name(),
                    inc.getPriority(),
                    tag,
                    inc.getLatitude(),
                    inc.getLongitude(),
                    inc.getNotes(),
                    inc.getCreatedAt(),
                    inc.getId() != null ? responderCounts.getOrDefault(inc.getId(), 0) : 0
            ));
        }

        list.sort((a, b) -> Integer.compare(tagRank(a.triageTag()), tagRank(b.triageTag())));

        return new DisasterDtos.DisasterOverview(getStatus(), list, red, yellow, green, black);
    }

    @Transactional
    public void updateTriageTag(UUID actorId, UUID incidentId, String tag, String notes) {
        String normalizedTag = tag == null ? "" : tag.trim().toUpperCase(Locale.ROOT);
        if (!VALID_TRIAGE_TAGS.contains(normalizedTag)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_TRIAGE_TAG",
                    "Triage tag must be one of RED, YELLOW, GREEN, or BLACK");
        }
        Incident incident = incidents.findById(incidentId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "INCIDENT_NOT_FOUND", "Incident was not found"));
        String cleanNotes = notes != null && !notes.isBlank() ? notes.trim() : null;
        incident.updateTriage(normalizedTag, cleanNotes, actorId);
        incidents.save(incident);
        if (incidentService != null) {
            incidentService.broadcastUpdate(incident);
        }
        if (emergencyNotifications != null) {
            emergencyNotifications.notifySosUpdated(incident, actorId, normalizedTag);
        }
        audit.record(actorId, "TRIAGE_TAG_UPDATED", "INCIDENT", incidentId,
                Map.of("tag", normalizedTag, "notes", cleanNotes != null ? cleanNotes : ""));
    }

    private DisasterModeState loadState() {
        return disasterStates.findById(SINGLETON_ID).orElseGet(DisasterModeState::new);
    }

    private DisasterDtos.DisasterStatus toStatus(DisasterModeState state, int activeCount, int mobilizedCount) {
        return new DisasterDtos.DisasterStatus(
                state.isActive(),
                state.getDisasterType(),
                state.getDisasterLevel(),
                state.getAffectedArea(),
                state.getActivatedAt(),
                activeCount,
                mobilizedCount
        );
    }

    private int tagRank(String tag) {
        return switch (tag) {
            case "RED" -> 1;
            case "YELLOW" -> 2;
            case "GREEN" -> 3;
            case "BLACK" -> 4;
            default -> 5;
        };
    }

    private String inferDefaultTag(Incident inc) {
        String p = inc.getPriority();
        if ("CRITICAL".equalsIgnoreCase(p)) return "RED";
        if ("HIGH".equalsIgnoreCase(p)) return "YELLOW";
        return "GREEN";
    }
}
