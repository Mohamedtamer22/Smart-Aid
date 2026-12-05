package com.smartaid.platform.notification;

import com.smartaid.platform.common.SandboxAdapterStatus;

public interface FcmPushAdapter {
    FcmDeliveryResult send(FcmPushMessage message);

    boolean isLive();

    SandboxAdapterStatus adapterStatus();
}
