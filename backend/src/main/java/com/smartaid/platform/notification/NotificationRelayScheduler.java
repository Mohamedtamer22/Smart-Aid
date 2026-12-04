package com.smartaid.platform.notification;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

@Component
public class NotificationRelayScheduler {
    private static final Logger log = LoggerFactory.getLogger(NotificationRelayScheduler.class);

    private final NotificationDispatchExecutor dispatchExecutor;

    public NotificationRelayScheduler(NotificationDispatchExecutor dispatchExecutor) {
        this.dispatchExecutor = dispatchExecutor;
    }

    @Scheduled(fixedDelayString = "${smartaid.notifications.relay-interval-ms:5000}")
    public void relay() {
        try {
            dispatchExecutor.relayDueDeliveries();
        } catch (RuntimeException ex) {
            log.warn("Notification relay scheduler pass failed: {}", ex.getMessage());
        }
    }
}
