package com.smartaid.platform.smarter;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import java.time.Instant;
import java.util.List;

public final class HospitalDtos {
    private HospitalDtos() { }

    public record HospitalResponse(
            String id,
            String name,
            double latitude,
            double longitude,
            Integer estimatedCongestion,
            boolean verified,
            List<String> specialties,
            List<String> resources,
            boolean sandboxData,
            Instant updatedAt
    ) {
        public HospitalResponse(String id, String name, double latitude, double longitude, Instant updatedAt) {
            this(id, name, latitude, longitude, null, true, List.of(), List.of(), false, updatedAt);
        }
    }

    public record UpdateCapacityRequest(
            @NotNull @Min(0) @Max(100) Integer estimatedCongestion,
            String sourceNote
    ) { }

    public record HospitalCapacityResponse(
            String id,
            String name,
            Integer estimatedCongestion,
            Instant updatedAt,
            String sourceNote
    ) { }
}
