package com.smartaid.platform.admin;

import jakarta.validation.constraints.DecimalMax;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

public class AdminDtos {
    public record SystemOverview(
        long totalUsers,
        long totalVolunteers,
        long pendingVolunteerVerifications,
        long activeIncidents,
        long totalHospitals,
        long totalAmbulances,
        long totalAeds
    ) {}

    public record UserSummary(
        UUID id,
        String email,
        String displayName,
        boolean enabled,
        List<String> roles,
        Instant createdAt
    ) {}

    public record UpdateUserRolesRequest(
        @NotEmpty List<String> roles
    ) {}

    public record UpdateUserStatusRequest(
        boolean enabled
    ) {}

    public record VolunteerSummary(
        UUID userId,
        String email,
        String displayName,
        boolean verified,
        boolean available,
        Double latitude,
        Double longitude,
        Instant updatedAt
    ) {}

    public record CreateHospitalRequest(
        @NotBlank @Size(max = 120) String name,
        @NotNull @DecimalMin("-90.0") @DecimalMax("90.0") Double latitude,
        @NotNull @DecimalMin("-180.0") @DecimalMax("180.0") Double longitude,
        @Min(0) @Max(100) Integer estimatedCongestion,
        List<@Size(max = 64) String> specialties,
        List<@Size(max = 64) String> resources
    ) {}

    public record AuditLogEntry(
        UUID id,
        UUID actorId,
        String action,
        String entityType,
        UUID entityId,
        String traceId,
        Instant createdAt
    ) {}

    public record PendingOrganizationItem(
        String orgType,
        UUID id,
        String name,
        String registrationNumber,
        String address,
        String phone,
        UUID ownerUserId,
        String ownerEmail,
        String status,
        boolean verified,
        Double latitude,
        Double longitude,
        Instant createdAt
    ) {}

    public record VerifyOrganizationRequest(
        @NotNull Boolean approved,
        @Size(max = 500) String notes,
        @DecimalMin("-90.0") @DecimalMax("90.0") Double latitude,
        @DecimalMin("-180.0") @DecimalMax("180.0") Double longitude
    ) {
        public VerifyOrganizationRequest(Boolean approved, String notes) {
            this(approved, notes, null, null);
        }
    }

    public record VerifyOrganizationResponse(
        String orgType,
        UUID id,
        String name,
        boolean verified,
        String verificationStatus,
        UUID linkedHospitalId,
        String notes,
        Instant reviewedAt
    ) {}
}
