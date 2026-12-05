package com.smartaid.platform.smarter;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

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
            Instant updatedAt,
            Integer erBedsAvailable,
            Integer icuBedsAvailable,
            Integer totalErBeds,
            Integer totalIcuBeds
    ) {
        public HospitalResponse(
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
            this(id, name, latitude, longitude, estimatedCongestion, verified, specialties, resources,
                    sandboxData, updatedAt, null, null, null, null);
        }

        public HospitalResponse(String id, String name, double latitude, double longitude, Instant updatedAt) {
            this(id, name, latitude, longitude, null, true, List.of(), List.of(), false, updatedAt,
                    null, null, null, null);
        }
    }

    public record UpdateCapacityRequest(
            @NotNull @Min(0) @Max(100) Integer estimatedCongestion,
            String sourceNote,
            @Min(0) Integer erBedsAvailable,
            @Min(0) Integer icuBedsAvailable
    ) {
        public UpdateCapacityRequest(Integer estimatedCongestion, String sourceNote) {
            this(estimatedCongestion, sourceNote, null, null);
        }
    }

    public record UpdateCapabilitiesRequest(
            @Min(0) Integer erBedsAvailable,
            @Min(0) Integer icuBedsAvailable,
            @Min(0) Integer totalErBeds,
            @Min(0) Integer totalIcuBeds,
            List<@Size(max = 80) String> specialties,
            List<@Size(max = 80) String> resources
    ) { }

    public record HospitalCapacityResponse(
            String id,
            String name,
            Integer estimatedCongestion,
            Instant updatedAt,
            String sourceNote
    ) { }

    public record HospitalCaseAckRequest(
            @NotNull Boolean accepted,
            @Size(max = 500) String notes
    ) { }

    public record HospitalCaseItem(
            UUID incidentId,
            String emergencyType,
            String status,
            String priority,
            String triageTag,
            double latitude,
            double longitude,
            UUID assignedAmbulanceId,
            String ambulanceCallSign,
            UUID assignedDoctorId,
            String assignedDoctorName,
            Integer etaToHospitalMinutes,
            Instant createdAt,
            UUID handoverId,
            String handoverStatus,
            String triageSummary,
            Instant handoverTransferredAt
    ) { }

    public record HospitalCasesResponse(
            UUID hospitalId,
            String hospitalName,
            List<HospitalCaseItem> cases
    ) { }
}
