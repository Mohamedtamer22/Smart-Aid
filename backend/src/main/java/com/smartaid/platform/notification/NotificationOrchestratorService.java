package com.smartaid.platform.notification;

import java.time.Clock;
import java.time.Instant;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.function.Function;
import java.util.stream.Collectors;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

@Service
public class NotificationOrchestratorService {
    private final NotificationEventRepository events;
    private final NotificationRepository notifications;
    private final NotificationDeliveryRepository deliveries;
    private final UserNotificationPreferencesRepository preferencesRepo;
    private final NotificationDispatchExecutor dispatchExecutor;
    private final Clock clock;

    @Autowired
    public NotificationOrchestratorService(
            NotificationEventRepository events,
            NotificationRepository notifications,
            NotificationDeliveryRepository deliveries,
            UserNotificationPreferencesRepository preferencesRepo,
            NotificationDispatchExecutor dispatchExecutor
    ) {
        this(events, notifications, deliveries, preferencesRepo, dispatchExecutor, Clock.systemDefaultZone());
    }

    public NotificationOrchestratorService(
            NotificationEventRepository events,
            NotificationRepository notifications,
            NotificationDeliveryRepository deliveries,
            UserNotificationPreferencesRepository preferencesRepo,
            NotificationDispatchExecutor dispatchExecutor,
            Clock clock
    ) {
        this.events = events;
        this.notifications = notifications;
        this.deliveries = deliveries;
        this.preferencesRepo = preferencesRepo;
        this.dispatchExecutor = dispatchExecutor;
        this.clock = clock != null ? clock : Clock.systemDefaultZone();
    }

    /**
     * Persists the outbox event, deduplicated user notification rows, and per-channel delivery
     * ledger within the caller's transaction, then triggers WebSocket and FCM dispatch strictly
     * after transaction commit.
     */
    @Transactional
    public NotificationEvent dispatch(NotificationDispatchRequest request) {
        if (request == null || request.eventKey() == null || request.eventKey().isBlank()) {
            throw new IllegalArgumentException("Notification eventKey is required");
        }

        NotificationEvent existing = events.findByEventKey(request.eventKey()).orElse(null);
        if (existing != null) {
            return existing;
        }

        NotificationCategory category = request.category() != null ? request.category() : NotificationCategory.SYSTEM;
        NotificationPriority priority = request.priority() != null ? request.priority() : NotificationPriority.NORMAL;
        NotificationType type = request.notificationType() != null ? request.notificationType() : NotificationType.SYSTEM;

        NotificationEvent savedEvent = events.save(new NotificationEvent(
                request.eventKey(),
                request.eventType() != null ? request.eventType() : type.name(),
                category,
                request.aggregateType() != null ? request.aggregateType() : "SYSTEM",
                request.aggregateId(),
                request.actorId(),
                request.payload()
        ));

        Map<UUID, NotificationDispatchRequest.RecipientSpec> uniqueRecipients = new LinkedHashMap<>();
        if (request.recipients() != null) {
            for (NotificationDispatchRequest.RecipientSpec spec : request.recipients()) {
                if (spec != null && spec.userId() != null) {
                    uniqueRecipients.putIfAbsent(spec.userId(), spec);
                }
            }
        }

        if (!uniqueRecipients.isEmpty()) {
            Map<UUID, UserNotificationPreferences> prefsMap = preferencesRepo.findAllById(uniqueRecipients.keySet()).stream()
                    .collect(Collectors.toMap(UserNotificationPreferences::getUserId, Function.identity()));

            Map<UUID, NotificationRecord> existingRecords = notifications
                    .findByEventKeyAndUserIdIn(request.eventKey(), uniqueRecipients.keySet())
                    .stream()
                    .collect(Collectors.toMap(NotificationRecord::getUserId, Function.identity(), (a, b) -> a));

            List<NotificationDelivery> pendingDeliveries = new ArrayList<>();
            Instant now = Instant.now(clock);
            LocalTime currentLocalTime = LocalTime.ofInstant(now, clock.getZone());

            for (NotificationDispatchRequest.RecipientSpec spec : uniqueRecipients.values()) {
                UUID userId = spec.userId();
                NotificationRecord record = existingRecords.get(userId);
                if (record == null) {
                    String title = spec.titleOverride() != null ? spec.titleOverride() : request.defaultTitle();
                    String body = spec.bodyOverride() != null ? spec.bodyOverride() : request.defaultBody();
                    String actionRoute = spec.actionRouteOverride() != null
                            ? spec.actionRouteOverride()
                            : request.defaultActionRoute();
                    record = notifications.saveAndFlush(new NotificationRecord(
                            userId,
                            type,
                            title,
                            body,
                            request.eventKey(),
                            category,
                            priority,
                            request.aggregateType(),
                            request.aggregateId(),
                            actionRoute,
                            request.payload()
                    ));
                }

                NotificationDelivery inApp = new NotificationDelivery(
                        savedEvent.getId(), record.getId(), userId, DeliveryChannel.IN_APP, DeliveryStatus.DELIVERED);
                inApp.markDelivered(null);
                pendingDeliveries.add(inApp);

                if (spec.websocket()) {
                    pendingDeliveries.add(new NotificationDelivery(
                            savedEvent.getId(), record.getId(), userId, DeliveryChannel.WEBSOCKET, DeliveryStatus.PENDING));
                }

                if (spec.fcm()) {
                    UserNotificationPreferences prefs = prefsMap.getOrDefault(userId, UserNotificationPreferences.defaults(userId));
                    String skipReason = evaluateFcmPreferenceSkip(prefs, category, priority, currentLocalTime);
                    NotificationDelivery fcmDelivery = new NotificationDelivery(
                            savedEvent.getId(), record.getId(), userId, DeliveryChannel.FCM, DeliveryStatus.PENDING);
                    if (skipReason != null) {
                        fcmDelivery.markSkippedPreference(skipReason);
                    } else {
                        fcmDelivery.setNextRetryAt(now);
                    }
                    pendingDeliveries.add(fcmDelivery);
                }
            }

            deliveries.saveAll(pendingDeliveries);
        }

        UUID eventId = savedEvent.getId();
        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = request.topicBroadcasts() != null
                ? List.copyOf(request.topicBroadcasts())
                : List.of();

        if (TransactionSynchronizationManager.isSynchronizationActive()) {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
                @Override
                public void afterCommit() {
                    dispatchExecutor.dispatchCommittedEvent(eventId, broadcasts);
                }
            });
        } else {
            dispatchExecutor.dispatchCommittedEvent(eventId, broadcasts);
        }

        return savedEvent;
    }

    /**
     * Evaluates user notification preferences for FCM push.
     * CRITICAL emergency alerts are NEVER suppressed by quiet hours.
     */
    static String evaluateFcmPreferenceSkip(
            UserNotificationPreferences prefs,
            NotificationCategory category,
            NotificationPriority priority,
            LocalTime currentLocalTime
    ) {
        if (prefs == null) {
            return null;
        }
        if (!prefs.isPushEnabled()) {
            return "PUSH_DISABLED_BY_USER";
        }
        if (category == NotificationCategory.BLOOD && !prefs.isBloodDonationAlertsEnabled()) {
            return "BLOOD_ALERTS_DISABLED_BY_USER";
        }
        if (category == NotificationCategory.PHARMACY && !prefs.isPharmacyAlertsEnabled()) {
            return "PHARMACY_ALERTS_DISABLED_BY_USER";
        }
        if (category == NotificationCategory.LAB && !prefs.isLabAlertsEnabled()) {
            return "LAB_ALERTS_DISABLED_BY_USER";
        }
        if (priority != NotificationPriority.CRITICAL && prefs.isWithinQuietHours(currentLocalTime)) {
            return "QUIET_HOURS_ACTIVE";
        }
        return null;
    }
}
