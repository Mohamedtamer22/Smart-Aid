package com.smartaid.platform.notification;

import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.Map;

public record FcmPushMessage(
        String fcmToken,
        String title,
        String body,
        String notificationId,
        String eventType,
        String entityType,
        String entityId,
        String actionRoute,
        String priority,
        String androidChannelId,
        boolean emergencySoundEnabled,
        boolean emergencyVibrationEnabled
) {
    /**
     * Returns strictly non-sensitive routing metadata allowed in lock-screen/FCM payloads.
     * Clinical/PHI values (blood type, allergies, medications, lab values, vital signs, etc.)
     * are never permitted in FCM payloads.
     */
    public Map<String, String> toSafeDataMap() {
        Map<String, String> data = new LinkedHashMap<>();
        putIfNonBlank(data, "notificationId", notificationId);
        putIfNonBlank(data, "eventType", eventType);
        putIfNonBlank(data, "entityType", entityType);
        putIfNonBlank(data, "entityId", entityId);
        putIfNonBlank(data, "actionRoute", actionRoute);
        putIfNonBlank(data, "priority", priority);
        putIfNonBlank(data, "channelId", androidChannelId);
        data.put("emergencySoundEnabled", Boolean.toString(emergencySoundEnabled));
        data.put("emergencyVibrationEnabled", Boolean.toString(emergencyVibrationEnabled));
        return Collections.unmodifiableMap(data);
    }

    private static void putIfNonBlank(Map<String, String> map, String key, String value) {
        if (value != null && !value.isBlank()) {
            map.put(key, value);
        }
    }
}
