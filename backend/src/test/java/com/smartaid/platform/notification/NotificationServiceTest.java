package com.smartaid.platform.notification;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import org.junit.jupiter.api.Test;

class NotificationServiceTest {
    @Test
    void broadcastInsertsForRealUsersInsteadOfTheZeroUuid() {
        NotificationRepository repo = mock(NotificationRepository.class);
        when(repo.insertForAllEnabledUsers(anyString(), anyString(), anyString())).thenReturn(3);
        int created = new NotificationService(repo).broadcast(NotificationType.SYSTEM, "t", "b");
        assertEquals(3, created);
        verify(repo).insertForAllEnabledUsers(eq("SYSTEM"), eq("t"), eq("b"));
    }

    @Test
    void broadcastTruncatesToColumnLimits() {
        NotificationRepository repo = mock(NotificationRepository.class);
        new NotificationService(repo).broadcast(NotificationType.SYSTEM, "x".repeat(300), "y".repeat(2000));
        verify(repo).insertForAllEnabledUsers(eq("SYSTEM"), eq("x".repeat(160)), eq("y".repeat(1000)));
    }
}
