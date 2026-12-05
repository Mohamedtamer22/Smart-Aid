package com.smartaid.platform.notification;

import java.util.List;
import java.util.Map;
import java.util.UUID;

public record NotificationDispatchRequest(
        String eventKey,
        String eventType,
        NotificationType notificationType,
        NotificationCategory category,
        NotificationPriority priority,
        String aggregateType,
        UUID aggregateId,
        UUID actorId,
        String defaultTitle,
        String defaultBody,
        String defaultActionRoute,
        Map<String, Object> payload,
        List<RecipientSpec> recipients,
        List<TopicBroadcast> topicBroadcasts
) {
    public record RecipientSpec(
            UUID userId,
            String titleOverride,
            String bodyOverride,
            String actionRouteOverride,
            boolean websocket,
            boolean fcm
    ) {
        public static RecipientSpec allChannels(UUID userId) {
            return new RecipientSpec(userId, null, null, null, true, true);
        }

        public static RecipientSpec inAppAndWebsocket(UUID userId) {
            return new RecipientSpec(userId, null, null, null, true, false);
        }

        public static RecipientSpec withActionRoute(UUID userId, String actionRouteOverride, boolean fcm) {
            return new RecipientSpec(userId, null, null, actionRouteOverride, true, fcm);
        }
    }

    public record TopicBroadcast(String destination, Object payload) { }
}
