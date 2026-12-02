package com.smartaid.platform.notification;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.smartaid.platform.auth.Role;
import com.smartaid.platform.auth.UserAccount;
import com.smartaid.platform.auth.UserAccountRepository;
import java.lang.reflect.Field;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

class NotificationServiceTest {
    private NotificationRepository notifications;
    private UserAccountRepository users;
    private NotificationService service;

    @BeforeEach
    void setUp() {
        notifications = mock(NotificationRepository.class);
        users = mock(UserAccountRepository.class);
        service = new NotificationService(notifications, users);
    }

    @Test
    @SuppressWarnings("unchecked")
    void broadcast_fans_out_to_enabled_users_and_never_uses_nil_uuid() throws Exception {
        UUID u1Id = UUID.randomUUID();
        UUID u2Id = UUID.randomUUID();
        UserAccount u1 = userWithId(u1Id, "u1@smartaid.local");
        UserAccount u2 = userWithId(u2Id, "u2@smartaid.local");
        when(users.findByEnabledTrue()).thenReturn(List.of(u1, u2));

        service.broadcast(NotificationType.SYSTEM, "Disaster Alert", "Activate protocol");

        ArgumentCaptor<List<NotificationRecord>> captor = ArgumentCaptor.forClass(List.class);
        verify(notifications).saveAll(captor.capture());
        List<NotificationRecord> saved = captor.getValue();
        assertEquals(2, saved.size());
        UUID nilUuid = UUID.fromString("00000000-0000-0000-0000-000000000000");
        assertEquals(u1Id, saved.get(0).getUserId());
        assertEquals(u2Id, saved.get(1).getUserId());
        assertNotEquals(nilUuid, saved.get(0).getUserId());
        assertNotEquals(nilUuid, saved.get(1).getUserId());
    }

    @Test
    void broadcast_does_nothing_when_no_enabled_users_exist() {
        when(users.findByEnabledTrue()).thenReturn(List.of());
        service.broadcast(NotificationType.SYSTEM, "Title", "Body");
        verify(notifications, never()).saveAll(anyList());
    }

    private UserAccount userWithId(UUID id, String email) throws Exception {
        UserAccount ua = new UserAccount(email, "hash", "Test User", mock(Role.class));
        Field f = UserAccount.class.getDeclaredField("id");
        f.setAccessible(true);
        f.set(ua, id);
        return ua;
    }
}
