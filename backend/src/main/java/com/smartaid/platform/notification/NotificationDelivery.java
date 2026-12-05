package com.smartaid.platform.notification;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.PrePersist;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "notification_deliveries")
public class NotificationDelivery {
    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    @Column(name = "event_id", nullable = false)
    private UUID eventId;

    @Column(name = "notification_id")
    private UUID notificationId;

    @Column(name = "user_id", nullable = false)
    private UUID userId;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 24)
    private DeliveryChannel channel;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 32)
    private DeliveryStatus status = DeliveryStatus.PENDING;

    @Column(name = "attempt_count", nullable = false)
    private int attemptCount;

    @Column(name = "next_retry_at")
    private Instant nextRetryAt;

    @Column(name = "last_attempt_at")
    private Instant lastAttemptAt;

    @Column(name = "delivered_at")
    private Instant deliveredAt;

    @Column(name = "provider_message_id", length = 200)
    private String providerMessageId;

    @Column(name = "last_error", length = 500)
    private String lastError;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    protected NotificationDelivery() { }

    public NotificationDelivery(UUID eventId, UUID notificationId, UUID userId, DeliveryChannel channel, DeliveryStatus status) {
        this.eventId = eventId;
        this.notificationId = notificationId;
        this.userId = userId;
        this.channel = channel;
        this.status = status != null ? status : DeliveryStatus.PENDING;
    }

    @PrePersist
    void created() {
        if (createdAt == null) createdAt = Instant.now();
    }

    public void markDelivered(String providerMessageId) {
        Instant now = Instant.now();
        this.attemptCount += 1;
        this.lastAttemptAt = now;
        this.deliveredAt = now;
        this.status = DeliveryStatus.DELIVERED;
        this.nextRetryAt = null;
        this.lastError = null;
        this.providerMessageId = truncate(providerMessageId, 200);
    }

    public void markSkippedOffline(String reason) {
        Instant now = Instant.now();
        this.attemptCount += 1;
        this.lastAttemptAt = now;
        this.status = DeliveryStatus.SKIPPED_OFFLINE;
        this.nextRetryAt = null;
        this.lastError = truncate(reason, 500);
    }

    public void markSkippedNoToken() {
        Instant now = Instant.now();
        this.attemptCount += 1;
        this.lastAttemptAt = now;
        this.status = DeliveryStatus.SKIPPED_NO_TOKEN;
        this.nextRetryAt = null;
        this.lastError = null;
    }

    public void markSkippedPreference(String reason) {
        this.status = DeliveryStatus.SKIPPED_PREFERENCE;
        this.nextRetryAt = null;
        this.lastError = truncate(reason, 500);
    }

    public void markRetrying(Instant nextRetryAt, String error) {
        Instant now = Instant.now();
        this.attemptCount += 1;
        this.lastAttemptAt = now;
        this.status = DeliveryStatus.RETRYING;
        this.nextRetryAt = nextRetryAt;
        this.lastError = truncate(error, 500);
    }

    public void markFailed(String error, String providerMessageId) {
        Instant now = Instant.now();
        this.attemptCount += 1;
        this.lastAttemptAt = now;
        this.status = DeliveryStatus.FAILED;
        this.nextRetryAt = null;
        this.lastError = truncate(error, 500);
        this.providerMessageId = truncate(providerMessageId, 200);
    }

    public UUID getId() { return id; }
    public UUID getEventId() { return eventId; }
    public UUID getNotificationId() { return notificationId; }
    public UUID getUserId() { return userId; }
    public DeliveryChannel getChannel() { return channel; }
    public DeliveryStatus getStatus() { return status; }
    public int getAttemptCount() { return attemptCount; }
    public Instant getNextRetryAt() { return nextRetryAt; }
    public void setNextRetryAt(Instant nextRetryAt) { this.nextRetryAt = nextRetryAt; }
    public Instant getLastAttemptAt() { return lastAttemptAt; }
    public Instant getDeliveredAt() { return deliveredAt; }
    public String getProviderMessageId() { return providerMessageId; }
    public String getLastError() { return lastError; }
    public Instant getCreatedAt() { return createdAt; }

    private static String truncate(String val, int maxLen) {
        if (val == null) return null;
        return val.length() <= maxLen ? val : val.substring(0, maxLen);
    }
}
