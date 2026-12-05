package com.smartaid.platform.notification;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyCollection;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.lang.reflect.Field;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.messaging.simp.user.SimpUser;
import org.springframework.messaging.simp.user.SimpUserRegistry;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

class NotificationOrchestratorTest {

    @Test
    void dispatch_persistsOutboxRecordsAndDeliveries_deduplicatesRecipientsAndEventKey() throws Exception {
        NotificationEventRepository events = mock(NotificationEventRepository.class);
        NotificationRepository notifications = mock(NotificationRepository.class);
        NotificationDeliveryRepository deliveries = mock(NotificationDeliveryRepository.class);
        UserNotificationPreferencesRepository prefsRepo = mock(UserNotificationPreferencesRepository.class);
        NotificationDispatchExecutor executor = mock(NotificationDispatchExecutor.class);

        UUID u1 = UUID.randomUUID();
        UUID u2 = UUID.randomUUID();
        UUID incId = UUID.randomUUID();

        when(events.findByEventKey("SOS_CREATED:" + incId + ":v1")).thenReturn(Optional.empty());
        when(events.save(any(NotificationEvent.class))).thenAnswer(inv -> {
            NotificationEvent ev = inv.getArgument(0);
            setField(ev, "id", UUID.randomUUID());
            return ev;
        });
        when(prefsRepo.findAllById(anyCollection())).thenReturn(List.of());
        when(notifications.findByEventKeyAndUserIdIn(any(), anyCollection())).thenReturn(List.of());
        when(notifications.saveAndFlush(any(NotificationRecord.class))).thenAnswer(inv -> {
            NotificationRecord r = inv.getArgument(0);
            setField(r, "id", UUID.randomUUID());
            return r;
        });
        when(deliveries.saveAll(anyList())).thenAnswer(inv -> inv.getArgument(0));

        Clock fixedClock = Clock.fixed(Instant.parse("2026-12-03T12:00:00Z"), ZoneOffset.UTC);
        NotificationOrchestratorService orchestrator = new NotificationOrchestratorService(
                events, notifications, deliveries, prefsRepo, executor, fixedClock);

        NotificationDispatchRequest req = new NotificationDispatchRequest(
                "SOS_CREATED:" + incId + ":v1",
                "SOS_CREATED",
                NotificationType.EMERGENCY_ALERT,
                NotificationCategory.EMERGENCY,
                NotificationPriority.CRITICAL,
                "INCIDENT",
                incId,
                u1,
                "Emergency SOS",
                "SOS created",
                "/emergencies/" + incId,
                Map.of("priority", "CRITICAL"),
                List.of(
                        NotificationDispatchRequest.RecipientSpec.allChannels(u1),
                        NotificationDispatchRequest.RecipientSpec.allChannels(u1), // duplicate recipient
                        NotificationDispatchRequest.RecipientSpec.inAppAndWebsocket(u2)
                ),
                List.of(new NotificationDispatchRequest.TopicBroadcast("/topic/ecc/incidents", Map.of("incidentId", incId.toString())))
        );

        NotificationEvent saved = orchestrator.dispatch(req);
        assertNotNull(saved.getId());

        // Only 2 unique recipients -> 2 notification records (u1 gets 3 deliveries, u2 gets 2 deliveries = 5)
        verify(notifications, times(2)).saveAndFlush(any(NotificationRecord.class));
        @SuppressWarnings("unchecked")
        ArgumentCaptor<List<NotificationDelivery>> delivCaptor = ArgumentCaptor.forClass(List.class);
        verify(deliveries).saveAll(delivCaptor.capture());
        assertEquals(5, delivCaptor.getValue().size());
        verify(executor).dispatchCommittedEvent(eq(saved.getId()), anyList());

        // Idempotent duplicate eventKey must return existing event without re-inserting
        when(events.findByEventKey("SOS_CREATED:" + incId + ":v1")).thenReturn(Optional.of(saved));
        orchestrator.dispatch(req);
        verify(notifications, times(2)).saveAndFlush(any(NotificationRecord.class));
    }

    @Test
    void dispatch_defersToAfterCommit_andDoesNotDispatchOnRollback() throws Exception {
        NotificationEventRepository events = mock(NotificationEventRepository.class);
        NotificationRepository notifications = mock(NotificationRepository.class);
        NotificationDeliveryRepository deliveries = mock(NotificationDeliveryRepository.class);
        UserNotificationPreferencesRepository prefsRepo = mock(UserNotificationPreferencesRepository.class);
        NotificationDispatchExecutor executor = mock(NotificationDispatchExecutor.class);

        UUID userId = UUID.randomUUID();
        UUID eventId = UUID.randomUUID();
        when(events.findByEventKey(any())).thenReturn(Optional.empty());
        when(events.save(any(NotificationEvent.class))).thenAnswer(inv -> {
            NotificationEvent ev = inv.getArgument(0);
            setField(ev, "id", eventId);
            return ev;
        });
        when(prefsRepo.findAllById(anyCollection())).thenReturn(List.of());
        when(notifications.findByEventKeyAndUserIdIn(any(), anyCollection())).thenReturn(List.of());
        when(notifications.saveAndFlush(any(NotificationRecord.class))).thenAnswer(inv -> {
            NotificationRecord r = inv.getArgument(0);
            setField(r, "id", UUID.randomUUID());
            return r;
        });

        NotificationOrchestratorService orchestrator = new NotificationOrchestratorService(
                events, notifications, deliveries, prefsRepo, executor, Clock.systemUTC());

        NotificationDispatchRequest req = new NotificationDispatchRequest(
                "TEST:1:v1", "SOS_CREATED", NotificationType.EMERGENCY_ALERT,
                NotificationCategory.EMERGENCY, NotificationPriority.CRITICAL,
                "INCIDENT", UUID.randomUUID(), userId, "Title", "Body", "/test", Map.of(),
                List.of(NotificationDispatchRequest.RecipientSpec.allChannels(userId)),
                List.of()
        );

        // Simulate rollback
        TransactionSynchronizationManager.initSynchronization();
        try {
            orchestrator.dispatch(req);
            verifyNoInteractions(executor);
            for (TransactionSynchronization sync : TransactionSynchronizationManager.getSynchronizations()) {
                sync.afterCompletion(TransactionSynchronization.STATUS_ROLLED_BACK);
            }
            verifyNoInteractions(executor);
        } finally {
            TransactionSynchronizationManager.clearSynchronization();
        }

        // Simulate commit
        TransactionSynchronizationManager.initSynchronization();
        try {
            orchestrator.dispatch(req);
            verifyNoInteractions(executor);
            for (TransactionSynchronization sync : TransactionSynchronizationManager.getSynchronizations()) {
                sync.afterCommit();
            }
            verify(executor).dispatchCommittedEvent(eq(eventId), anyList());
        } finally {
            TransactionSynchronizationManager.clearSynchronization();
        }
    }

    @Test
    void preferences_suppressNonCriticalDuringQuietHours_andCategoryDisabled_butNeverSuppressCritical() {
        UUID userId = UUID.randomUUID();
        UserNotificationPreferences prefs = UserNotificationPreferences.defaults(userId);
        prefs.setQuietHoursEnabled(true);
        prefs.setQuietHoursStart(LocalTime.of(22, 0));
        prefs.setQuietHoursEnd(LocalTime.of(7, 0));

        // Overnight quiet hours at 23:30 and 06:15 suppress NORMAL, allow at 12:00
        assertEquals("QUIET_HOURS_ACTIVE", NotificationOrchestratorService.evaluateFcmPreferenceSkip(
                prefs, NotificationCategory.EMERGENCY, NotificationPriority.HIGH, LocalTime.of(23, 30)));
        assertEquals("QUIET_HOURS_ACTIVE", NotificationOrchestratorService.evaluateFcmPreferenceSkip(
                prefs, NotificationCategory.EMERGENCY, NotificationPriority.NORMAL, LocalTime.of(6, 15)));
        assertNull(NotificationOrchestratorService.evaluateFcmPreferenceSkip(
                prefs, NotificationCategory.EMERGENCY, NotificationPriority.HIGH, LocalTime.of(12, 0)));

        // CRITICAL is NEVER suppressed by quiet hours
        assertNull(NotificationOrchestratorService.evaluateFcmPreferenceSkip(
                prefs, NotificationCategory.EMERGENCY, NotificationPriority.CRITICAL, LocalTime.of(23, 30)));

        // Category opt-out
        prefs.setQuietHoursEnabled(false);
        prefs.setBloodDonationAlertsEnabled(false);
        prefs.setPharmacyAlertsEnabled(false);
        prefs.setLabAlertsEnabled(false);
        assertEquals("BLOOD_ALERTS_DISABLED_BY_USER", NotificationOrchestratorService.evaluateFcmPreferenceSkip(
                prefs, NotificationCategory.BLOOD, NotificationPriority.HIGH, LocalTime.of(12, 0)));
        assertEquals("PHARMACY_ALERTS_DISABLED_BY_USER", NotificationOrchestratorService.evaluateFcmPreferenceSkip(
                prefs, NotificationCategory.PHARMACY, NotificationPriority.NORMAL, LocalTime.of(12, 0)));
        assertEquals("LAB_ALERTS_DISABLED_BY_USER", NotificationOrchestratorService.evaluateFcmPreferenceSkip(
                prefs, NotificationCategory.LAB, NotificationPriority.HIGH, LocalTime.of(12, 0)));

        prefs.setPushEnabled(false);
        assertEquals("PUSH_DISABLED_BY_USER", NotificationOrchestratorService.evaluateFcmPreferenceSkip(
                prefs, NotificationCategory.SYSTEM, NotificationPriority.NORMAL, LocalTime.of(12, 0)));
    }

    @Test
    void executor_handlesWebsocketOnlineOffline_sandboxFcm_noToken_andBackoffRetries() throws Exception {
        NotificationEventRepository events = mock(NotificationEventRepository.class);
        NotificationRepository notifications = mock(NotificationRepository.class);
        NotificationDeliveryRepository deliveries = mock(NotificationDeliveryRepository.class);
        UserPushTokenRepository pushTokens = mock(UserPushTokenRepository.class);
        UserNotificationPreferencesRepository prefsRepo = mock(UserNotificationPreferencesRepository.class);
        FcmPushAdapter fcmAdapter = mock(FcmPushAdapter.class);
        SimpMessagingTemplate websocket = mock(SimpMessagingTemplate.class);
        SimpUserRegistry registry = mock(SimpUserRegistry.class);

        Clock fixedClock = Clock.fixed(Instant.parse("2026-12-03T15:00:00Z"), ZoneOffset.UTC);
        NotificationDispatchExecutor executor = new NotificationDispatchExecutor(
                events, notifications, deliveries, pushTokens, prefsRepo, fcmAdapter, websocket, registry, fixedClock);

        UUID eventId = UUID.randomUUID();
        UUID onlineUser = UUID.randomUUID();
        UUID offlineUser = UUID.randomUUID();

        NotificationEvent event = new NotificationEvent(
                "LAB_RESULT_AVAILABLE:" + eventId + ":v1",
                "LAB_RESULT_AVAILABLE",
                NotificationCategory.LAB,
                "LAB_APPOINTMENT",
                eventId,
                null,
                Map.of()
        );
        setField(event, "id", eventId);

        NotificationRecord recOnline = new NotificationRecord(
                onlineUser, NotificationType.LAB_RESULT_AVAILABLE, "Lab Ready",
                "Troponin 2.4 ng/mL for patient@example.com +201005551234",
                event.getEventKey(), NotificationCategory.LAB, NotificationPriority.HIGH,
                "LAB_APPOINTMENT", eventId, "/healthcare/labs/appointments/" + eventId, Map.of()
        );
        setField(recOnline, "id", UUID.randomUUID());

        NotificationRecord recOffline = new NotificationRecord(
                offlineUser, NotificationType.LAB_RESULT_AVAILABLE, "Lab Ready", "Report available",
                event.getEventKey(), NotificationCategory.LAB, NotificationPriority.HIGH,
                "LAB_APPOINTMENT", eventId, "/healthcare/labs/appointments/" + eventId, Map.of()
        );
        setField(recOffline, "id", UUID.randomUUID());

        NotificationDelivery wsOnline = new NotificationDelivery(
                eventId, recOnline.getId(), onlineUser, DeliveryChannel.WEBSOCKET, DeliveryStatus.PENDING);
        NotificationDelivery wsOffline = new NotificationDelivery(
                eventId, recOffline.getId(), offlineUser, DeliveryChannel.WEBSOCKET, DeliveryStatus.PENDING);
        NotificationDelivery fcmNoToken = new NotificationDelivery(
                eventId, recOffline.getId(), offlineUser, DeliveryChannel.FCM, DeliveryStatus.PENDING);
        NotificationDelivery fcmTransient = new NotificationDelivery(
                eventId, recOnline.getId(), onlineUser, DeliveryChannel.FCM, DeliveryStatus.PENDING);

        when(events.findById(eventId)).thenReturn(Optional.of(event));
        when(deliveries.findByEventIdAndStatus(eventId, DeliveryStatus.PENDING))
                .thenReturn(List.of(wsOnline, wsOffline, fcmNoToken, fcmTransient));
        when(notifications.findAllById(anyCollection())).thenReturn(List.of(recOnline, recOffline));
        when(notifications.countByUserIdAndReadAtIsNull(any())).thenReturn(2L);
        when(prefsRepo.findAllById(anyCollection())).thenReturn(List.of());
        when(registry.getUser(onlineUser.toString())).thenReturn(mock(SimpUser.class));
        when(registry.getUser(offlineUser.toString())).thenReturn(null);

        UserPushToken token = new UserPushToken(onlineUser, PushPlatform.ANDROID, "fcm-token-123456789", "dev1", "2.0");
        when(pushTokens.findByUserIdAndActiveTrue(offlineUser)).thenReturn(List.of());
        when(pushTokens.findByUserIdAndActiveTrue(onlineUser)).thenReturn(List.of(token));
        when(fcmAdapter.send(any(FcmPushMessage.class)))
                .thenReturn(FcmDeliveryResult.retryableFailure("503 Unavailable"));

        executor.dispatchCommittedEvent(eventId, List.of());

        // WebSocket online vs offline
        assertEquals(DeliveryStatus.DELIVERED, wsOnline.getStatus());
        assertEquals(DeliveryStatus.SKIPPED_OFFLINE, wsOffline.getStatus());
        verify(websocket).convertAndSend(eq("/topic/users/" + onlineUser + "/notifications"), any(Object.class));
        verify(websocket, never()).convertAndSend(eq("/topic/users/" + offlineUser + "/notifications"), any(Object.class));

        // Zero-PHI check on FCM push payload
        ArgumentCaptor<FcmPushMessage> fcmCaptor = ArgumentCaptor.forClass(FcmPushMessage.class);
        verify(fcmAdapter).send(fcmCaptor.capture());
        FcmPushMessage sentMsg = fcmCaptor.getValue();
        assertFalse(sentMsg.body().contains("Troponin"));
        assertFalse(sentMsg.body().contains("patient@example.com"));
        assertEquals("A new laboratory report is available in your Smart Aid account.", sentMsg.body());
        assertEquals(ZeroPhiPushSanitizer.CHANNEL_CARE_UPDATES, sentMsg.androidChannelId());

        // FCM no token -> SKIPPED_NO_TOKEN
        assertEquals(DeliveryStatus.SKIPPED_NO_TOKEN, fcmNoToken.getStatus());

        // FCM transient failure attempt 1 -> RETRYING +15s
        assertEquals(DeliveryStatus.RETRYING, fcmTransient.getStatus());
        assertEquals(1, fcmTransient.getAttemptCount());
        assertEquals(Instant.parse("2026-12-03T15:00:15Z"), fcmTransient.getNextRetryAt());
        assertNotNull(event.getProcessedAt());

        // Verify exponential backoff progression 60s -> 5m -> 15m -> FAILED on 5th attempt
        when(events.findUnprocessedBefore(any(), any())).thenReturn(List.of());
        when(events.findAllById(anyCollection())).thenReturn(List.of(event));
        when(deliveries.findDueDeliveries(eq(DeliveryChannel.FCM), anyCollection(), any(), any()))
                .thenReturn(List.of(fcmTransient));

        executor.relayDueDeliveries(); // attempt 2 -> +60s
        assertEquals(DeliveryStatus.RETRYING, fcmTransient.getStatus());
        assertEquals(2, fcmTransient.getAttemptCount());
        assertEquals(Instant.parse("2026-12-03T15:01:00Z"), fcmTransient.getNextRetryAt());

        executor.relayDueDeliveries(); // attempt 3 -> +5m
        assertEquals(DeliveryStatus.RETRYING, fcmTransient.getStatus());
        assertEquals(3, fcmTransient.getAttemptCount());
        assertEquals(Instant.parse("2026-12-03T15:05:00Z"), fcmTransient.getNextRetryAt());

        executor.relayDueDeliveries(); // attempt 4 -> +15m
        assertEquals(DeliveryStatus.RETRYING, fcmTransient.getStatus());
        assertEquals(4, fcmTransient.getAttemptCount());
        assertEquals(Instant.parse("2026-12-03T15:15:00Z"), fcmTransient.getNextRetryAt());

        executor.relayDueDeliveries(); // attempt 5 -> FAILED (max 5 attempts)
        assertEquals(DeliveryStatus.FAILED, fcmTransient.getStatus());
        assertEquals(5, fcmTransient.getAttemptCount());
        assertNull(fcmTransient.getNextRetryAt());
    }

    @Test
    void executor_deactivatesPermanentInvalidTokens_andRecordsSandboxFailureCleanly() throws Exception {
        NotificationEventRepository events = mock(NotificationEventRepository.class);
        NotificationRepository notifications = mock(NotificationRepository.class);
        NotificationDeliveryRepository deliveries = mock(NotificationDeliveryRepository.class);
        UserPushTokenRepository pushTokens = mock(UserPushTokenRepository.class);
        UserNotificationPreferencesRepository prefsRepo = mock(UserNotificationPreferencesRepository.class);
        SimpMessagingTemplate websocket = mock(SimpMessagingTemplate.class);
        SimpUserRegistry registry = mock(SimpUserRegistry.class);

        Clock fixedClock = Clock.fixed(Instant.parse("2026-12-03T15:00:00Z"), ZoneOffset.UTC);

        // 1. Sandbox adapter test
        NotificationDispatchExecutor sandboxExecutor = new NotificationDispatchExecutor(
                events, notifications, deliveries, pushTokens, prefsRepo,
                new SandboxFcmPushAdapter(), websocket, registry, fixedClock);

        UUID eventId = UUID.randomUUID();
        UUID userId = UUID.randomUUID();
        NotificationEvent event = new NotificationEvent(
                "SOS_CREATED:" + eventId + ":v1", "SOS_CREATED", NotificationCategory.EMERGENCY,
                "INCIDENT", eventId, userId, Map.of());
        setField(event, "id", eventId);

        NotificationDelivery sandboxFcm = new NotificationDelivery(
                eventId, null, userId, DeliveryChannel.FCM, DeliveryStatus.PENDING);
        UserPushToken token = new UserPushToken(userId, PushPlatform.ANDROID, "valid-token-xyz", "dev1", "2.0");

        when(events.findById(eventId)).thenReturn(Optional.of(event));
        when(deliveries.findByEventIdAndStatus(eventId, DeliveryStatus.PENDING)).thenReturn(List.of(sandboxFcm));
        when(pushTokens.findByUserIdAndActiveTrue(userId)).thenReturn(List.of(token));
        when(prefsRepo.findAllById(anyCollection())).thenReturn(List.of());

        sandboxExecutor.dispatchCommittedEvent(eventId, List.of());
        assertEquals(DeliveryStatus.FAILED, sandboxFcm.getStatus());
        assertEquals("SANDBOX_MODE_NO_FCM_CREDENTIALS", sandboxFcm.getLastError());
        assertEquals("SANDBOX_LOGGED", sandboxFcm.getProviderMessageId());
        assertNull(sandboxFcm.getNextRetryAt());
        assertTrue(token.isActive());

        // 2. Permanent invalid token test
        FcmPushAdapter invalidTokenAdapter = mock(FcmPushAdapter.class);
        when(invalidTokenAdapter.send(any())).thenReturn(FcmDeliveryResult.permanentTokenInvalid("UNREGISTERED"));
        NotificationDispatchExecutor liveExecutor = new NotificationDispatchExecutor(
                events, notifications, deliveries, pushTokens, prefsRepo,
                invalidTokenAdapter, websocket, registry, fixedClock);

        NotificationDelivery invalidFcm = new NotificationDelivery(
                eventId, null, userId, DeliveryChannel.FCM, DeliveryStatus.PENDING);
        when(deliveries.findByEventIdAndStatus(eventId, DeliveryStatus.PENDING)).thenReturn(List.of(invalidFcm));

        liveExecutor.dispatchCommittedEvent(eventId, List.of());
        assertFalse(token.isActive());
        verify(pushTokens).save(token);
        assertEquals(DeliveryStatus.FAILED, invalidFcm.getStatus());
        assertEquals("UNREGISTERED", invalidFcm.getLastError());
    }

    private static void setField(Object target, String name, Object value) throws Exception {
        Field f = target.getClass().getDeclaredField(name);
        f.setAccessible(true);
        f.set(target, value);
    }
}
