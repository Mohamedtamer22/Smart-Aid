package com.smartaid.platform.notification;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.PrePersist;
import jakarta.persistence.PreUpdate;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "user_push_tokens")
public class UserPushToken {
    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    @Column(name = "user_id", nullable = false)
    private UUID userId;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 16)
    private PushPlatform platform;

    @Column(name = "fcm_token", nullable = false, unique = true, length = 512)
    private String fcmToken;

    @Column(name = "device_id", length = 128)
    private String deviceId;

    @Column(name = "app_version", length = 32)
    private String appVersion;

    @Column(nullable = false)
    private boolean active = true;

    @Column(name = "last_seen_at", nullable = false)
    private Instant lastSeenAt;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    protected UserPushToken() { }

    public UserPushToken(UUID userId, PushPlatform platform, String fcmToken, String deviceId, String appVersion) {
        this.userId = userId;
        this.platform = platform;
        this.fcmToken = fcmToken;
        this.deviceId = truncate(deviceId, 128);
        this.appVersion = truncate(appVersion, 32);
        this.active = true;
    }

    @PrePersist
    void created() {
        Instant now = Instant.now();
        if (createdAt == null) createdAt = now;
        if (updatedAt == null) updatedAt = now;
        if (lastSeenAt == null) lastSeenAt = now;
    }

    @PreUpdate
    void updated() {
        Instant now = Instant.now();
        updatedAt = now;
        if (lastSeenAt == null) lastSeenAt = now;
    }

    public void reassignAndActivate(UUID userId, PushPlatform platform, String deviceId, String appVersion) {
        this.userId = userId;
        this.platform = platform;
        this.deviceId = truncate(deviceId, 128);
        this.appVersion = truncate(appVersion, 32);
        this.active = true;
        Instant now = Instant.now();
        this.lastSeenAt = now;
        this.updatedAt = now;
    }

    public void deactivate() {
        this.active = false;
        this.updatedAt = Instant.now();
    }

    public UUID getId() { return id; }
    public UUID getUserId() { return userId; }
    public PushPlatform getPlatform() { return platform; }
    public String getFcmToken() { return fcmToken; }
    public String getDeviceId() { return deviceId; }
    public String getAppVersion() { return appVersion; }
    public boolean isActive() { return active; }
    public Instant getLastSeenAt() { return lastSeenAt; }
    public Instant getCreatedAt() { return createdAt; }
    public Instant getUpdatedAt() { return updatedAt; }

    private static String truncate(String val, int maxLen) {
        if (val == null) return null;
        return val.length() <= maxLen ? val : val.substring(0, maxLen);
    }
}
