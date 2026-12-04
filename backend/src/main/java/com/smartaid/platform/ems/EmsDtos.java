package com.smartaid.platform.ems;

import com.smartaid.platform.incident.IncidentDtos;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

public final class EmsDtos {
    private EmsDtos() { }

    public record IncidentSummary(
            String id,
            String emergencyType,
            String status,
            String priority,
            IncidentDtos.Location location,
            Instant createdAt,
            String triageTag,
            UUID assignedHospitalId,
            UUID assignedAmbulanceId,
            UUID assignedDoctorId,
            Integer etaToSceneMinutes,
            Integer etaToHospitalMinutes
    ) {
        public IncidentSummary(String id, String emergencyType, String status, String priority,
                               IncidentDtos.Location location, Instant createdAt) {
            this(id, emergencyType, status, priority, location, createdAt, null, null, null, null, null, null);
        }
    }

    public record TimelineEvent(String fromStatus, String toStatus, String reason, Instant createdAt) { }

    public record ResponderAssignmentItem(
            @NotNull UUID volunteerId,
            @Size(max = 64) String taskType,
            @Size(max = 500) String taskNotes
    ) { }

    public record AssignRespondersRequest(
            @Valid @NotEmpty @Size(min = 1, max = 3) List<@NotNull @Valid ResponderAssignmentItem> responders
    ) { }

    public record AssignAmbulanceRequest(
            @NotNull UUID ambulanceId,
            @Min(1) Integer etaMinutes
    ) { }

    public record SelectHospitalRequest(
            @NotNull UUID hospitalId,
            @Min(1) Integer etaMinutes,
            @Size(max = 500) String reason
    ) { }

    public record AssignDoctorRequest(
            @NotNull UUID doctorUserId,
            @Size(max = 500) String notes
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
