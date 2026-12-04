package com.smartaid.platform.notification;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import java.util.function.Function;
import java.util.stream.Collectors;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.data.domain.PageRequest;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.messaging.simp.user.SimpUserRegistry;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

@Service
public class NotificationDispatchExecutor {
    private static final Logger log = LoggerFactory.getLogger(NotificationDispatchExecutor.class);

    public static final int MAX_FCM_ATTEMPTS = 5;
    private static final List<Duration> BACKOFF_DELAYS = List.of(
            Duration.ofSeconds(15),
            Duration.ofSeconds(60),
            Duration.ofMinutes(5),
            Duration.ofMinutes(15),
            Duration.ofMinutes(60)
    );

    private final NotificationEventRepository events;
    private final NotificationRepository notifications;
    private final NotificationDeliveryRepository deliveries;
    private final UserPushTokenRepository pushTokens;
    private final UserNotificationPreferencesRepository preferencesRepo;
    private final FcmPushAdapter fcmPushAdapter;
    private final SimpMessagingTemplate websocket;
    private final SimpUserRegistry simpUserRegistry;
    private final Clock clock;

    @Autowired
    public NotificationDispatchExecutor(
            NotificationEventRepository events,
            NotificationRepository notifications,
            NotificationDeliveryRepository deliveries,
            UserPushTokenRepository pushTokens,
            UserNotificationPreferencesRepository preferencesRepo,
            FcmPushAdapter fcmPushAdapter,
            ObjectProvider<SimpMessagingTemplate> websocketProvider,
            ObjectProvider<SimpUserRegistry> simpUserRegistryProvider
    ) {
        this(
                events,
                notifications,
                deliveries,
                pushTokens,
                preferencesRepo,
                fcmPushAdapter,
                websocketProvider.getIfAvailable(),
                simpUserRegistryProvider.getIfAvailable(),
                Clock.systemUTC()
        );
    }

    public NotificationDispatchExecutor(
            NotificationEventRepository events,
            NotificationRepository notifications,
            NotificationDeliveryRepository deliveries,
            UserPushTokenRepository pushTokens,
            UserNotificationPreferencesRepository preferencesRepo,
            FcmPushAdapter fcmPushAdapter,
            SimpMessagingTemplate websocket,
            SimpUserRegistry simpUserRegistry,
            Clock clock
    ) {
        this.events = events;
        this.notifications = notifications;
        this.deliveries = deliveries;
        this.pushTokens = pushTokens;
        this.preferencesRepo = preferencesRepo;
        this.fcmPushAdapter = fcmPushAdapter;
        this.websocket = websocket;
        this.simpUserRegistry = simpUserRegistry;
        this.clock = clock != null ? clock : Clock.systemUTC();
    }

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void dispatchCommittedEvent(UUID eventId, List<NotificationDispatchRequest.TopicBroadcast> topicBroadcasts) {
        NotificationEvent event = events.findById(eventId).orElse(null);
        if (event == null) {
            return;
        }

        if (topicBroadcasts != null && websocket != null) {
            for (NotificationDispatchRequest.TopicBroadcast broadcast : topicBroadcasts) {
                if (broadcast == null || broadcast.destination() == null || broadcast.payload() == null) {
                    continue;
                }
                try {
                    websocket.convertAndSend(broadcast.destination(), broadcast.payload());
                } catch (RuntimeException ex) {
                    log.warn("STOMP broadcast to {} failed for event {}: {}",
                            broadcast.destination(), event.getEventKey(), ex.getMessage());
                }
            }
        }

        List<NotificationDelivery> pending = deliveries.findByEventIdAndStatus(eventId, DeliveryStatus.PENDING);
        if (!pending.isEmpty()) {
            processDeliveriesForEvent(event, pending);
        }

        event.markProcessed();
        events.save(event);
    }

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void relayDueDeliveries() {
        Instant now = Instant.now(clock);

        // 1. Pick up any outbox events missed by afterCommit (older than 5s)
        List<NotificationEvent> missedEvents = events.findUnprocessedBefore(now.minusSeconds(5), PageRequest.of(0, 25));
        for (NotificationEvent event : missedEvents) {
            List<NotificationDelivery> pending = deliveries.findByEventIdAndStatus(event.getId(), DeliveryStatus.PENDING);
            if (!pending.isEmpty()) {
                processDeliveriesForEvent(event, pending);
            }
            event.markProcessed();
            events.save(event);
        }

        // 2. Retry due FCM deliveries
        List<NotificationDelivery> dueFcm = deliveries.findDueDeliveries(
                DeliveryChannel.FCM,
                List.of(DeliveryStatus.PENDING, DeliveryStatus.RETRYING),
                now,
                PageRequest.of(0, 50)
        );
        if (dueFcm.isEmpty()) {
            return;
        }

        Set<UUID> eventIds = dueFcm.stream().map(NotificationDelivery::getEventId).collect(Collectors.toSet());
        Map<UUID, NotificationEvent> eventMap = events.findAllById(eventIds).stream()
                .collect(Collectors.toMap(NotificationEvent::getId, Function.identity()));

        Set<UUID> notificationIds = dueFcm.stream()
                .map(NotificationDelivery::getNotificationId)
                .filter(Objects::nonNull)
                .collect(Collectors.toSet());
        Map<UUID, NotificationRecord> recordMap = notificationIds.isEmpty()
                ? Map.of()
                : notifications.findAllById(notificationIds).stream()
                        .collect(Collectors.toMap(NotificationRecord::getId, Function.identity()));

        Set<UUID> userIds = dueFcm.stream().map(NotificationDelivery::getUserId).collect(Collectors.toSet());
        Map<UUID, UserNotificationPreferences> prefsMap = preferencesRepo.findAllById(userIds).stream()
                .collect(Collectors.toMap(UserNotificationPreferences::getUserId, Function.identity()));

        for (NotificationDelivery delivery : dueFcm) {
            NotificationEvent event = eventMap.get(delivery.getEventId());
            if (event == null) {
                delivery.markFailed("ORPHAN_EVENT_MISSING", null);
                continue;
            }
            NotificationRecord record = delivery.getNotificationId() != null ? recordMap.get(delivery.getNotificationId()) : null;
            UserNotificationPreferences prefs = prefsMap.getOrDefault(
                    delivery.getUserId(), UserNotificationPreferences.defaults(delivery.getUserId()));
            deliverFcmSingle(delivery, event, record, prefs, now);
        }
        deliveries.saveAll(dueFcm);
    }

    private void processDeliveriesForEvent(NotificationEvent event, List<NotificationDelivery> pending) {
        Instant now = Instant.now(clock);
        Set<UUID> notificationIds = pending.stream()
                .map(NotificationDelivery::getNotificationId)
                .filter(Objects::nonNull)
                .collect(Collectors.toSet());
        Map<UUID, NotificationRecord> recordMap = notificationIds.isEmpty()
                ? Map.of()
                : notifications.findAllById(notificationIds).stream()
                        .collect(Collectors.toMap(NotificationRecord::getId, Function.identity()));

        Set<UUID> userIds = pending.stream().map(NotificationDelivery::getUserId).collect(Collectors.toSet());
        Map<UUID, UserNotificationPreferences> prefsMap = preferencesRepo.findAllById(userIds).stream()
                .collect(Collectors.toMap(UserNotificationPreferences::getUserId, Function.identity()));

        Map<UUID, Long> unreadCache = new HashMap<>();

        for (NotificationDelivery delivery : pending) {
            NotificationRecord record = delivery.getNotificationId() != null
                    ? recordMap.get(delivery.getNotificationId())
                    : null;
            if (delivery.getChannel() == DeliveryChannel.WEBSOCKET) {
                long unreadCount = unreadCache.computeIfAbsent(
                        delivery.getUserId(), notifications::countByUserIdAndReadAtIsNull);
                deliverWebsocketSingle(delivery, event, record, unreadCount);
            } else if (delivery.getChannel() == DeliveryChannel.FCM) {
                UserNotificationPreferences prefs = prefsMap.getOrDefault(
                        delivery.getUserId(), UserNotificationPreferences.defaults(delivery.getUserId()));
                deliverFcmSingle(delivery, event, record, prefs, now);
            }
        }
        deliveries.saveAll(pending);
    }

    private void deliverWebsocketSingle(
            NotificationDelivery delivery,
            NotificationEvent event,
            NotificationRecord record,
            long unreadCount
    ) {
        if (record == null || websocket == null) {
            delivery.markSkippedOffline("WEBSOCKET_BROKER_OR_RECORD_UNAVAILABLE");
            return;
        }
        boolean hasActiveSession = simpUserRegistry != null
                && simpUserRegistry.getUser(delivery.getUserId().toString()) != null;
        if (!hasActiveSession) {
            delivery.markSkippedOffline("NO_ACTIVE_STOMP_SESSION");
            return;
        }

        NotificationDtos.UserNotificationWsEnvelope envelope = new NotificationDtos.UserNotificationWsEnvelope(
                record.getId() != null ? record.getId().toString() : null,
                event.getId() != null ? event.getId().toString() : null,
                event.getEventKey(),
                event.getEventType(),
                record.getType() != null ? record.getType().name() : null,
                record.getCategory() != null ? record.getCategory().name() : null,
                record.getPriority() != null ? record.getPriority().name() : null,
                record.getTitle(),
                record.getBody(),
                record.getEntityType(),
                record.getEntityId() != null ? record.getEntityId().toString() : null,
                record.getActionRoute(),
                unreadCount,
                record.getReadAt() != null,
                record.getCreatedAt()
        );

        try {
            websocket.convertAndSend("/topic/users/" + delivery.getUserId() + "/notifications", envelope);
            delivery.markDelivered(null);
        } catch (RuntimeException ex) {
            log.warn("WebSocket delivery to user {} failed: {}", delivery.getUserId(), ex.getMessage());
            delivery.markSkippedOffline("WEBSOCKET_SEND_ERROR: " + ex.getMessage());
        }
    }

    private void deliverFcmSingle(
            NotificationDelivery delivery,
            NotificationEvent event,
            NotificationRecord record,
            UserNotificationPreferences prefs,
            Instant now
    ) {
        List<UserPushToken> activeTokens = pushTokens.findByUserIdAndActiveTrue(delivery.getUserId());
        if (activeTokens.isEmpty()) {
            delivery.markSkippedNoToken();
            return;
        }

        boolean anyDelivered = false;
        boolean anySandbox = false;
        boolean anyRetryable = false;
        String deliveredMessageId = null;
        String lastError = null;

        for (UserPushToken token : activeTokens) {
            FcmPushMessage message = ZeroPhiPushSanitizer.buildPushMessage(token.getFcmToken(), event, record, prefs);
            FcmDeliveryResult result = fcmPushAdapter.send(message);
            switch (result.outcome()) {
                case DELIVERED -> {
                    anyDelivered = true;
                    deliveredMessageId = result.providerMessageId();
                }
                case SANDBOX_LOGGED -> {
                    anySandbox = true;
                    lastError = result.errorMessage();
                }
                case PERMANENT_TOKEN_INVALID -> {
                    token.deactivate();
                    pushTokens.save(token);
                    lastError = result.errorMessage();
                }
                case RETRYABLE_FAILURE -> {
                    anyRetryable = true;
                    lastError = result.errorMessage();
                }
            }
        }

        if (anyDelivered) {
            delivery.markDelivered(deliveredMessageId);
        } else if (anySandbox) {
            delivery.markFailed("SANDBOX_MODE_NO_FCM_CREDENTIALS", "SANDBOX_LOGGED");
        } else if (anyRetryable) {
            scheduleRetryOrFail(delivery, lastError, now);
        } else {
            delivery.markFailed(lastError != null ? lastError : "ALL_PUSH_TOKENS_INVALID", null);
        }
    }

    private void scheduleRetryOrFail(NotificationDelivery delivery, String error, Instant now) {
        int nextAttemptCount = delivery.getAttemptCount() + 1;
        if (nextAttemptCount >= MAX_FCM_ATTEMPTS) {
            delivery.markFailed(error != null ? error : "FCM_MAX_RETRY_ATTEMPTS_EXCEEDED", null);
            return;
        }
        Duration delay = backoffForAttempt(nextAttemptCount);
        delivery.markRetrying(now.plus(delay), error != null ? error : "FCM_TRANSIENT_FAILURE");
    }

    public static Duration backoffForAttempt(int attemptNumber) {
        if (attemptNumber <= 1) return BACKOFF_DELAYS.get(0);
        int idx = Math.min(attemptNumber - 1, BACKOFF_DELAYS.size() - 1);
        return BACKOFF_DELAYS.get(idx);
    }
}
