package com.smartaid.platform.notification;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import java.time.Instant;
import java.time.LocalTime;
import java.util.Map;

public final class NotificationDtos {
    private NotificationDtos() { }

    public record NotificationResponse(
            String id,
            String type,
            String title,
            String body,
            boolean read,
            Instant createdAt,
            String category,
            String priority,
            String entityType,
            String entityId,
            String actionRoute,
            Map<String, Object> payload
    ) {
        public NotificationResponse(String id, String type, String title, String body, boolean read, Instant createdAt) {
            this(id, type, title, body, read, createdAt, null, null, null, null, null, null);
        }
    }

    public record UnreadCountResponse(long unreadCount) { }

    public record ReadAllResponse(int updatedCount) { }

    public record RegisterPushTokenRequest(
            @NotBlank String platform,
            @NotBlank @Size(max = 512) String fcmToken,
            @Size(max = 128) String deviceId,
            @Size(max = 32) String appVersion
    ) { }

    public record RegisterPushTokenResponse(boolean registered, String platform) { }

    public record NotificationPreferencesDto(
            boolean pushEnabled,
            boolean emergencySoundEnabled,
            boolean emergencyVibrationEnabled,
            boolean quietHoursEnabled,
            LocalTime quietHoursStart,
            LocalTime quietHoursEnd,
            boolean bloodDonationAlertsEnabled,
            boolean pharmacyAlertsEnabled,
            boolean labAlertsEnabled
    ) { }

    public record UserNotificationWsEnvelope(
            String notificationId,
            String eventId,
            String eventKey,
            String eventType,
            String notificationType,
            String category,
            String priority,
            String title,
            String body,
            String entityType,
            String entityId,
            String actionRoute,
            long unreadCount,
            boolean read,
            Instant createdAt
    ) { }

    public record EccIncidentFeedEnvelope(
            String eventType,
            String incidentId,
            String emergencyType,
            String priority,
            String status,
            String triageTag,
            double latitude,
            double longitude,
            int assignedRespondersCount,
            Instant occurredAt
    ) { }

    public record DisasterBroadcastEnvelope(
            String eventType,
            boolean active,
            String disasterType,
            String disasterLevel,
            String affectedArea,
            Instant activatedAt
    ) { }

    public record PortalQueueEnvelope(
            String eventType,
            String portalType,
            String organizationId,
            String entityType,
            String entityId,
            String summary,
            Instant occurredAt
    ) { }
}
