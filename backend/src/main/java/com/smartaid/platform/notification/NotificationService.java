package com.smartaid.platform.notification;

import com.smartaid.platform.exception.ApiException;
import java.time.Instant;
import java.util.List;
import java.util.Locale;
import java.util.UUID;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class NotificationService {
    private final NotificationRepository notifications;
    private final UserPushTokenRepository pushTokens;
    private final UserNotificationPreferencesRepository preferencesRepo;

    public NotificationService(NotificationRepository notifications) {
        this(notifications, null, null);
    }

    @Autowired
    public NotificationService(
            NotificationRepository notifications,
            UserPushTokenRepository pushTokens,
            UserNotificationPreferencesRepository preferencesRepo
    ) {
        this.notifications = notifications;
        this.pushTokens = pushTokens;
        this.preferencesRepo = preferencesRepo;
    }

    @Transactional
    public void create(UUID userId, NotificationType type) {
        notifications.save(new NotificationRecord(userId, type));
    }

    @Transactional
    public void create(UUID userId, NotificationType type, String title, String body) {
        notifications.save(new NotificationRecord(userId, type, title, body));
    }

    /**
     * Creates one notification for every enabled user.
     * Returns the number of inserted rows.
     */
    @Transactional
    public int broadcast(NotificationType type, String title, String body) {
        String safeTitle = title == null
                ? type.name()
                : title.substring(0, Math.min(title.length(), 160));

        String safeBody = body == null
                ? type.name()
                : body.substring(0, Math.min(body.length(), 1000));

        return notifications.insertForAllEnabledUsers(
                type.name(), safeTitle, safeBody
        );
    }

    @Transactional(readOnly = true)
    public long unreadCount(UUID userId) {
        return notifications.countByUserIdAndReadAtIsNull(userId);
    }

    @Transactional(readOnly = true)
    public List<NotificationDtos.NotificationResponse> list(UUID userId) {
        return list(userId, false, null);
    }

    @Transactional(readOnly = true)
    public List<NotificationDtos.NotificationResponse> list(UUID userId, boolean unreadOnly, String categoryParam) {
        NotificationCategory category = parseCategory(categoryParam);
        List<NotificationRecord> records;
        if (category != null) {
            records = unreadOnly
                    ? notifications.findTop100ByUserIdAndCategoryAndReadAtIsNullOrderByCreatedAtDesc(userId, category)
                    : notifications.findTop100ByUserIdAndCategoryOrderByCreatedAtDesc(userId, category);
        } else {
            records = unreadOnly
                    ? notifications.findTop100ByUserIdAndReadAtIsNullOrderByCreatedAtDesc(userId)
                    : notifications.findTop100ByUserIdOrderByCreatedAtDesc(userId);
        }
        return records.stream().map(this::toResponse).toList();
    }

    @Transactional
    public NotificationDtos.NotificationResponse markRead(UUID userId, UUID id) {
        NotificationRecord notification = notifications.findByIdAndUserId(id, userId)
                .orElseThrow(() -> new ApiException(
                        HttpStatus.NOT_FOUND,
                        "NOTIFICATION_NOT_FOUND",
                        "Notification was not found"
                ));

        notification.markRead();
        return toResponse(notification);
    }

    @Transactional
    public NotificationDtos.ReadAllResponse markAllRead(UUID userId) {
        int updated = notifications.markAllReadByUserId(userId, Instant.now());
        return new NotificationDtos.ReadAllResponse(updated);
    }

    @Transactional
    public NotificationDtos.RegisterPushTokenResponse registerPushToken(
            UUID userId,
            NotificationDtos.RegisterPushTokenRequest request
    ) {
        if (pushTokens == null) {
            throw new IllegalStateException("Push token repository is not configured");
        }
        PushPlatform platform = parsePlatform(request.platform());
        String token = request.fcmToken().trim();
        UserPushToken entity = pushTokens.findByFcmToken(token)
                .map(existing -> {
                    existing.reassignAndActivate(userId, platform, trimOrNull(request.deviceId()), trimOrNull(request.appVersion()));
                    return existing;
                })
                .orElseGet(() -> new UserPushToken(userId, platform, token, trimOrNull(request.deviceId()), trimOrNull(request.appVersion())));
        pushTokens.save(entity);
        return new NotificationDtos.RegisterPushTokenResponse(true, platform.name());
    }

    @Transactional
    public void unregisterPushToken(UUID userId, String token) {
        if (pushTokens == null || token == null || token.isBlank()) {
            return;
        }
        pushTokens.findByFcmTokenAndUserId(token.trim(), userId).ifPresent(entity -> {
            entity.deactivate();
            pushTokens.save(entity);
        });
    }

    @Transactional(readOnly = true)
    public NotificationDtos.NotificationPreferencesDto getPreferences(UUID userId) {
        if (preferencesRepo == null) {
            return toPreferencesDto(UserNotificationPreferences.defaults(userId));
        }
        UserNotificationPreferences prefs = preferencesRepo.findById(userId)
                .orElseGet(() -> UserNotificationPreferences.defaults(userId));
        return toPreferencesDto(prefs);
    }

    @Transactional
    public NotificationDtos.NotificationPreferencesDto updatePreferences(
            UUID userId,
            NotificationDtos.NotificationPreferencesDto request
    ) {
        if (preferencesRepo == null) {
            throw new IllegalStateException("Notification preferences repository is not configured");
        }
        if (request.quietHoursEnabled() && (request.quietHoursStart() == null || request.quietHoursEnd() == null)) {
            throw new ApiException(
                    HttpStatus.BAD_REQUEST,
                    "INVALID_QUIET_HOURS",
                    "Both quietHoursStart and quietHoursEnd are required when quietHoursEnabled is true"
            );
        }
        UserNotificationPreferences prefs = preferencesRepo.findById(userId)
                .orElseGet(() -> new UserNotificationPreferences(userId));
        prefs.setPushEnabled(request.pushEnabled());
        prefs.setEmergencySoundEnabled(request.emergencySoundEnabled());
        prefs.setEmergencyVibrationEnabled(request.emergencyVibrationEnabled());
        prefs.setQuietHoursEnabled(request.quietHoursEnabled());
        prefs.setQuietHoursStart(request.quietHoursStart());
        prefs.setQuietHoursEnd(request.quietHoursEnd());
        prefs.setBloodDonationAlertsEnabled(request.bloodDonationAlertsEnabled());
        prefs.setPharmacyAlertsEnabled(request.pharmacyAlertsEnabled());
        prefs.setLabAlertsEnabled(request.labAlertsEnabled());
        UserNotificationPreferences saved = preferencesRepo.save(prefs);
        return toPreferencesDto(saved);
    }

    private NotificationCategory parseCategory(String raw) {
        if (raw == null || raw.isBlank()) {
            return null;
        }
        try {
            return NotificationCategory.valueOf(raw.trim().toUpperCase(Locale.ROOT));
        } catch (IllegalArgumentException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_NOTIFICATION_CATEGORY",
                    "Unsupported notification category: " + raw);
        }
    }

    private PushPlatform parsePlatform(String raw) {
        if (raw == null || raw.isBlank()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_PUSH_PLATFORM",
                    "Platform must be one of ANDROID, IOS, WEB");
        }
        try {
            return PushPlatform.valueOf(raw.trim().toUpperCase(Locale.ROOT));
        } catch (IllegalArgumentException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_PUSH_PLATFORM",
                    "Platform must be one of ANDROID, IOS, WEB");
        }
    }

    private NotificationDtos.NotificationResponse toResponse(NotificationRecord notification) {
        return new NotificationDtos.NotificationResponse(
                notification.getId() != null ? notification.getId().toString() : null,
                notification.getType().name(),
                notification.getTitle(),
                notification.getBody(),
                notification.getReadAt() != null,
                notification.getCreatedAt(),
                notification.getCategory() != null ? notification.getCategory().name() : null,
                notification.getPriority() != null ? notification.getPriority().name() : null,
                notification.getEntityType(),
                notification.getEntityId() != null ? notification.getEntityId().toString() : null,
                notification.getActionRoute(),
                notification.getPayload()
        );
    }

    private NotificationDtos.NotificationPreferencesDto toPreferencesDto(UserNotificationPreferences prefs) {
        return new NotificationDtos.NotificationPreferencesDto(
                prefs.isPushEnabled(),
                prefs.isEmergencySoundEnabled(),
                prefs.isEmergencyVibrationEnabled(),
                prefs.isQuietHoursEnabled(),
                prefs.getQuietHoursStart(),
                prefs.getQuietHoursEnd(),
                prefs.isBloodDonationAlertsEnabled(),
                prefs.isPharmacyAlertsEnabled(),
                prefs.isLabAlertsEnabled()
        );
    }

    private static String trimOrNull(String val) {
        if (val == null || val.isBlank()) return null;
        return val.trim();
    }
}