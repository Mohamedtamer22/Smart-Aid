package com.smartaid.platform.notification;

import java.util.Locale;
import java.util.regex.Pattern;

/**
 * Enforces Zero-PHI rules for FCM push payloads and lock-screen previews.
 */
public final class ZeroPhiPushSanitizer {
    public static final String CHANNEL_EMERGENCY_CRITICAL = "smartaid_emergency_critical";
    public static final String CHANNEL_CARE_UPDATES = "smartaid_care_updates";
    public static final String CHANNEL_SYSTEM_ALERTS = "smartaid_system_alerts";

    private static final Pattern EMAIL_PATTERN = Pattern.compile("[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}");
    private static final Pattern PHONE_PATTERN = Pattern.compile("(?<![A-Za-z0-9-])(?:\\+?\\d[\\d\\s\\-()]{7,}\\d)(?![A-Za-z0-9-])");

    private ZeroPhiPushSanitizer() { }

    public static FcmPushMessage buildPushMessage(
            String fcmToken,
            NotificationEvent event,
            NotificationRecord record,
            UserNotificationPreferences prefs
    ) {
        String eventType = event.getEventType();
        String priority = record != null && record.getPriority() != null
                ? record.getPriority().name()
                : NotificationPriority.NORMAL.name();

        String rawTitle = record != null ? record.getTitle() : eventType;
        String rawBody = safePushBodyForEvent(eventType, record != null ? record.getBody() : eventType);

        String safeTitle = sanitizeText(rawTitle, 120);
        String safeBody = sanitizeText(rawBody, 220);

        String channelId = resolveAndroidChannel(eventType, priority);
        boolean soundEnabled = prefs == null || prefs.isEmergencySoundEnabled();
        boolean vibrationEnabled = prefs == null || prefs.isEmergencyVibrationEnabled();

        return new FcmPushMessage(
                fcmToken,
                safeTitle,
                safeBody,
                record != null && record.getId() != null ? record.getId().toString() : null,
                eventType,
                event.getAggregateType(),
                event.getAggregateId() != null ? event.getAggregateId().toString() : null,
                record != null ? record.getActionRoute() : null,
                priority,
                channelId,
                soundEnabled,
                vibrationEnabled
        );
    }

    public static String resolveAndroidChannel(String eventType, String priority) {
        String typeUpper = eventType != null ? eventType.toUpperCase(Locale.ROOT) : "";
        if ("CRITICAL".equalsIgnoreCase(priority)
                || "SOS_CREATED".equals(typeUpper)
                || "VOLUNTEER_MATCHED".equals(typeUpper)
                || "HANDOVER_CREATED".equals(typeUpper)
                || "DISASTER_MODE_ACTIVATED".equals(typeUpper)) {
            return CHANNEL_EMERGENCY_CRITICAL;
        }
        if ("LOW".equalsIgnoreCase(priority)
                || "DISASTER_MODE_DEACTIVATED".equals(typeUpper)
                || "SYSTEM".equals(typeUpper)) {
            return CHANNEL_SYSTEM_ALERTS;
        }
        return CHANNEL_CARE_UPDATES;
    }

    /**
     * Ensures clinical/sensitive workflows emit strictly non-PHI generic lock-screen summaries
     * and require authenticated REST fetch on tap.
     */
    private static String safePushBodyForEvent(String eventType, String candidateBody) {
        if (eventType == null) {
            return candidateBody;
        }
        return switch (eventType.toUpperCase(Locale.ROOT)) {
            case "LAB_RESULT_AVAILABLE" ->
                    "A new laboratory report is available in your Smart Aid account.";
            case "HANDOVER_CREATED" ->
                    "A new incoming medical handover is awaiting review in your portal.";
            case "MEDICINE_ORDER_CREATED" ->
                    "A new pharmacy order has been received and is awaiting review.";
            case "MEDICINE_ORDER_UPDATED" ->
                    "Your pharmacy order status has been updated. Open Smart Aid for details.";
            case "MEDICINE_ASSISTANCE_UPDATED" ->
                    "There is an update on your medicine assistance case in Smart Aid.";
            case "PROVIDER_APPOINTMENT_CREATED" ->
                    "A new patient appointment has been scheduled in your provider portal.";
            case "PROVIDER_APPOINTMENT_UPDATED" ->
                    "A provider appointment status has been updated. Open Smart Aid for details.";
            case "BLOOD_REQUEST_CREATED" ->
                    "A new blood request requires attention. Open Smart Aid to review compatibility.";
            default -> candidateBody;
        };
    }

    static String sanitizeText(String raw, int maxLen) {
        if (raw == null || raw.isBlank()) {
            return "Smart Aid Notification";
        }
        String scrubbed = EMAIL_PATTERN.matcher(raw).replaceAll("[redacted]");
        scrubbed = PHONE_PATTERN.matcher(scrubbed).replaceAll("[redacted]");
        scrubbed = scrubbed.trim();
        return scrubbed.length() <= maxLen ? scrubbed : scrubbed.substring(0, maxLen);
    }
}
