package com.smartaid.platform.ems;

import com.smartaid.platform.incident.IncidentDtos;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

public final class EmsDtos {
    private EmsDtos() { }

    public record IncidentSummary(String id, String emergencyType, String status, String priority,
                                  IncidentDtos.Location location, Instant createdAt) { }

    public record TimelineEvent(String fromStatus, String toStatus, String reason, Instant createdAt) { }

    public record ResponderAssignmentItem(
            @NotNull UUID volunteerId,
            @Size(max = 64) String taskType,
            @Size(max = 500) String taskNotes
    ) { }

    public record AssignRespondersRequest(
            @Valid @NotEmpty @Size(min = 1, max = 3) List<@NotNull @Valid ResponderAssignmentItem> responders
    ) { }

    public record IncidentDetail(
            IncidentSummary incident,
            String notes,
            List<TimelineEvent> timeline,
            List<IncidentDtos.IncidentResponderSummary> responders
    ) {
        public IncidentDetail(IncidentSummary incident, String notes, List<TimelineEvent> timeline) {
            this(incident, notes, timeline, List.of());
        }
    }

    public record DashboardResponse(int activeIncidents, int criticalIncidents, List<IncidentSummary> incidents) { }
}
