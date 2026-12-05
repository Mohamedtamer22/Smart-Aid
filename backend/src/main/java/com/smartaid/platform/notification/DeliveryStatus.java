package com.smartaid.platform.notification;

public enum DeliveryStatus {
    PENDING,
    RETRYING,
    DELIVERED,
    FAILED,
    SKIPPED_NO_TOKEN,
    SKIPPED_OFFLINE,
    SKIPPED_PREFERENCE
}
