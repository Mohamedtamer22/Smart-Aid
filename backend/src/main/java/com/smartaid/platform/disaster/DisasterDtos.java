package com.smartaid.platform.disaster;

import jakarta.validation.constraints.DecimalMax;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.Size;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

public class DisasterDtos {
    public record DisasterStatus(
        boolean active,
        String disasterType,
        String disasterLevel,
        String affectedArea,
        Instant activatedAt,
        int activeIncidentsCount,
        int respondersMobilizedCount,
        String sourceType,
        String prototypeDisclaimer
    ) {
        public DisasterStatus(
            boolean active,
            String disasterType,
            String disasterLevel,
            String affectedArea,
            Instant activatedAt,
            int activeIncidentsCount,
            int respondersMobilizedCount
        ) {
            this(
                active,
                disasterType,
                disasterLevel,
                affectedArea,
                activatedAt,
                activeIncidentsCount,
                respondersMobilizedCount,
                "DATABASE_PERSISTED",
                "Prototype disaster coordination status for demonstration only; does not replace official civil defense or emergency services."
            );
        }
    }

    public record ActivateDisasterRequest(
        @NotBlank @Size(max = 64) String disasterType,
        @NotBlank @Size(max = 32) String disasterLevel,
        @NotBlank @Size(max = 200) String affectedArea,
        @DecimalMin("-90.0") @DecimalMax("90.0") Double centerLat,
        @DecimalMin("-180.0") @DecimalMax("180.0") Double centerLng,
        @Positive @DecimalMax("1000.0") Double radiusKm,
        @Size(max = 1000) String notes
    ) {}

    public record MassCasualtyIncident(
        UUID id,
        String emergencyType,
        String status,
        String priority,
        String triageTag, // RED, YELLOW, GREEN, BLACK
        double latitude,
        double longitude,
        String notes,
        Instant createdAt,
        int assignedRespondersCount
    ) {}

    public record UpdateTriageTagRequest(
        @NotBlank @Size(max = 16) String triageTag,
        @Size(max = 1000) String notes
    ) {}

    public record DisasterOverview(
        DisasterStatus status,
        List<MassCasualtyIncident> priorityQueue,
        int redCount,
        int yellowCount,
        int greenCount,
        int blackCount
    ) {}
}
