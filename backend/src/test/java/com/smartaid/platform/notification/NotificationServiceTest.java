package com.smartaid.platform.notification;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.smartaid.platform.exception.ApiException;
import java.time.LocalTime;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.http.HttpStatus;

class NotificationServiceTest {

    @Test
    void broadcastInsertsForEnabledUsersAndReturnsInsertedCount() {
        NotificationRepository repo = mock(NotificationRepository.class);
        when(repo.insertForAllEnabledUsers("SYSTEM", "Disaster Alert", "Activate protocol"))
                .thenReturn(3);

        NotificationService service = new NotificationService(repo);

        int created = service.broadcast(
                NotificationType.SYSTEM,
                "Disaster Alert",
                "Activate protocol"
        );

        assertEquals(3, created);
        verify(repo).insertForAllEnabledUsers(
                "SYSTEM", "Disaster Alert", "Activate protocol"
        );
    }

    @Test
    void broadcastTruncatesToDatabaseColumnLimits() {
        NotificationRepository repo = mock(NotificationRepository.class);
        NotificationService service = new NotificationService(repo);

        service.broadcast(
                NotificationType.SYSTEM,
                "x".repeat(300),
                "y".repeat(2000)
        );

        verify(repo).insertForAllEnabledUsers(
                "SYSTEM",
                "x".repeat(160),
                "y".repeat(1000)
        );
    }

    @Test
    void broadcastUsesTypeNameForNullTitleAndBody() {
        NotificationRepository repo = mock(NotificationRepository.class);
        NotificationService service = new NotificationService(repo);

        service.broadcast(NotificationType.SYSTEM, null, null);

        verify(repo).insertForAllEnabledUsers(
                "SYSTEM", "SYSTEM", "SYSTEM"
        );
    }

    @Test
    void unreadCountUsesRepositoryCount() {
        NotificationRepository repo = mock(NotificationRepository.class);
        UUID userId = UUID.randomUUID();

        when(repo.countByUserIdAndReadAtIsNull(userId)).thenReturn(5L);

        NotificationService service = new NotificationService(repo);

        assertEquals(5L, service.unreadCount(userId));
        verify(repo).countByUserIdAndReadAtIsNull(userId);
    }

    @Test
    void listFiltersByUnreadAndCategory_andMarkAllReadUpdatesAll() {
        NotificationRepository repo = mock(NotificationRepository.class);
        UserPushTokenRepository pushTokens = mock(UserPushTokenRepository.class);
        UserNotificationPreferencesRepository prefsRepo = mock(UserNotificationPreferencesRepository.class);
        NotificationService service = new NotificationService(repo, pushTokens, prefsRepo);

        UUID userId = UUID.randomUUID();
        NotificationRecord rec = new NotificationRecord(
                userId, NotificationType.SOS_CREATED, "SOS", "Created",
                "SOS_CREATED:1:v1", NotificationCategory.EMERGENCY, NotificationPriority.CRITICAL,
                "INCIDENT", UUID.randomUUID(), "/emergencies/1", Map.of("k", "v")
        );
        when(repo.findTop100ByUserIdAndCategoryAndReadAtIsNullOrderByCreatedAtDesc(userId, NotificationCategory.EMERGENCY))
                .thenReturn(List.of(rec));

        List<NotificationDtos.NotificationResponse> res = service.list(userId, true, "emergency");
        assertEquals(1, res.size());
        assertEquals("EMERGENCY", res.get(0).category());
        assertEquals("CRITICAL", res.get(0).priority());
        assertEquals("/emergencies/1", res.get(0).actionRoute());

        assertThrows(ApiException.class, () -> service.list(userId, false, "BOGUS_CATEGORY"));

        when(repo.markAllReadByUserId(eq(userId), any())).thenReturn(4);
        assertEquals(4, service.markAllRead(userId).updatedCount());
    }

    @Test
    void pushTokensAndPreferences_enforceOwnershipAndValidation() {
        NotificationRepository repo = mock(NotificationRepository.class);
        UserPushTokenRepository pushTokens = mock(UserPushTokenRepository.class);
        UserNotificationPreferencesRepository prefsRepo = mock(UserNotificationPreferencesRepository.class);
        NotificationService service = new NotificationService(repo, pushTokens, prefsRepo);

        UUID userA = UUID.randomUUID();
        UUID userB = UUID.randomUUID();

        UserPushToken existing = new UserPushToken(userA, PushPlatform.ANDROID, "fcm-tok-1", "d1", "1.0");
        when(pushTokens.findByFcmToken("fcm-tok-1")).thenReturn(Optional.of(existing));

        NotificationDtos.RegisterPushTokenResponse resp = service.registerPushToken(
                userB, new NotificationDtos.RegisterPushTokenRequest("android", "fcm-tok-1", "d2", "2.0"));
        assertTrue(resp.registered());
        assertEquals("ANDROID", resp.platform());
        assertEquals(userB, existing.getUserId());
        assertTrue(existing.isActive());

        when(pushTokens.findByFcmTokenAndUserId("fcm-tok-1", userB)).thenReturn(Optional.of(existing));
        service.unregisterPushToken(userB, "fcm-tok-1");
        assertFalse(existing.isActive());

        // Quiet hours validation
        ApiException invalidQuiet = assertThrows(ApiException.class, () -> service.updatePreferences(
                userB, new NotificationDtos.NotificationPreferencesDto(
                        true, true, true, true, LocalTime.of(22, 0), null, true, true, true)));
        assertEquals(HttpStatus.BAD_REQUEST, invalidQuiet.status());

        when(prefsRepo.findById(userB)).thenReturn(Optional.empty());
        when(prefsRepo.save(any())).thenAnswer(inv -> inv.getArgument(0));
        NotificationDtos.NotificationPreferencesDto updated = service.updatePreferences(
                userB, new NotificationDtos.NotificationPreferencesDto(
                        true, false, true, true, LocalTime.of(22, 0), LocalTime.of(7, 0), false, true, true));
        assertFalse(updated.emergencySoundEnabled());
        assertFalse(updated.bloodDonationAlertsEnabled());
        ArgumentCaptor<UserNotificationPreferences> captor = ArgumentCaptor.forClass(UserNotificationPreferences.class);
        verify(prefsRepo).save(captor.capture());
        assertEquals(LocalTime.of(22, 0), captor.getValue().getQuietHoursStart());
    }
}