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
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.UUID;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

@Entity
@Table(name = "notifications")
public class NotificationRecord {
    @Id @GeneratedValue(strategy = GenerationType.UUID) private UUID id;
    @Column(name = "user_id", nullable = false) private UUID userId;
    @Enumerated(EnumType.STRING) @Column(nullable = false, length = 40) private NotificationType type;
    @Column(nullable = false, length = 160) private String title;
    @Column(nullable = false, length = 1000) private String body;
    @Column(name = "read_at") private Instant readAt;
    @Column(name = "created_at", nullable = false) private Instant createdAt;

    @Column(name = "event_key", length = 160) private String eventKey;
    @Enumerated(EnumType.STRING) @Column(nullable = false, length = 32) private NotificationCategory category = NotificationCategory.SYSTEM;
    @Enumerated(EnumType.STRING) @Column(nullable = false, length = 16) private NotificationPriority priority = NotificationPriority.NORMAL;
    @Column(name = "entity_type", length = 64) private String entityType;
    @Column(name = "entity_id") private UUID entityId;
    @Column(name = "action_route", length = 255) private String actionRoute;
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "payload", nullable = false, columnDefinition = "jsonb")
    private Map<String, Object> payload = new LinkedHashMap<>();

    protected NotificationRecord() { }

    public NotificationRecord(UUID userId, NotificationType type) {
        this(userId, type, type.name(), type.name());
    }

    public NotificationRecord(UUID userId, NotificationType type, String title, String body) {
        this(userId, type, title, body, null, NotificationCategory.SYSTEM, NotificationPriority.NORMAL, null, null, null, null);
    }

    public NotificationRecord(
            UUID userId,
            NotificationType type,
            String title,
            String body,
            String eventKey,
            NotificationCategory category,
            NotificationPriority priority,
            String entityType,
            UUID entityId,
            String actionRoute,
            Map<String, Object> payload
    ) {
        this.userId = userId;
        this.type = type;
        this.title = truncate(title != null ? title : type.name(), 160);
        this.body = truncate(body != null ? body : type.name(), 1000);
        this.eventKey = truncate(eventKey, 160);
        this.category = category != null ? category : NotificationCategory.SYSTEM;
        this.priority = priority != null ? priority : NotificationPriority.NORMAL;
        this.entityType = truncate(entityType, 64);
        this.entityId = entityId;
        this.actionRoute = truncate(actionRoute, 255);
        this.payload = payload != null ? new LinkedHashMap<>(payload) : new LinkedHashMap<>();
    }

    @PrePersist
    void created() {
        if (createdAt == null) createdAt = Instant.now();
        if (category == null) category = NotificationCategory.SYSTEM;
        if (priority == null) priority = NotificationPriority.NORMAL;
        if (payload == null) payload = new LinkedHashMap<>();
    }

    public UUID getId() { return id; }
    public UUID getUserId() { return userId; }
    public NotificationType getType() { return type; }
    public String getTitle() { return title; }
    public String getBody() { return body; }
    public Instant getReadAt() { return readAt; }
    public Instant getCreatedAt() { return createdAt; }
    public String getEventKey() { return eventKey; }
    public NotificationCategory getCategory() { return category; }
    public NotificationPriority getPriority() { return priority; }
    public String getEntityType() { return entityType; }
    public UUID getEntityId() { return entityId; }
    public String getActionRoute() { return actionRoute; }
    public Map<String, Object> getPayload() { return payload; }
    public void markRead() { if (readAt == null) readAt = Instant.now(); }

    private static String truncate(String val, int maxLen) {
        if (val == null) return null;
        return val.length() <= maxLen ? val : val.substring(0, maxLen);
    }
}
