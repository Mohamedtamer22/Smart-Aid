package com.smartaid.platform.map;

import com.smartaid.platform.resource.ResourceDtos;
import com.smartaid.platform.smarter.HospitalDtos;
import java.time.Instant;
import java.util.List;

public final class MapDtos {
    private MapDtos() { }

    public record MapIncidentMarker(
            String id,
            String emergencyType,
            String priority,
            String status,
            double latitude,
            double longitude,
            Instant createdAt,
            int assignedResponderCount,
            String triagePriority,
            String notesSummary
    ) { }

    public record MapResponderMarker(
            String volunteerId,
            String displayName,
            Double latitude,
            Double longitude,
            boolean available,
            String activeMissionId,
            String taskType,
            Double distanceKm,
            List<String> skills
    ) { }

    public record MapFeedResponse(
            String prototypeDisclaimer,
            Instant generatedAt,
            String roleScope,
            List<MapIncidentMarker> incidents,
            List<MapResponderMarker> responders,
            List<HospitalDtos.HospitalResponse> hospitals,
            List<ResourceDtos.AedResponse> aeds,
            List<ResourceDtos.AmbulanceResponse> ambulances
    ) { }
}
