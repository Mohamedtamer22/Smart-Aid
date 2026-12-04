package com.smartaid.platform.notification;

import com.smartaid.platform.common.SandboxAdapterStatus;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/**
 * Default FCM adapter used when no Firebase service-account credentials are configured.
 * Records SANDBOX_MODE_NO_FCM_CREDENTIALS cleanly without falsifying live push delivery.
 */
public class SandboxFcmPushAdapter implements FcmPushAdapter {
    private static final Logger log = LoggerFactory.getLogger(SandboxFcmPushAdapter.class);

    @Override
    public FcmDeliveryResult send(FcmPushMessage message) {
        String tokenHint = message != null && message.fcmToken() != null && message.fcmToken().length() > 8
                ? message.fcmToken().substring(0, 8) + "..."
                : "token";
        log.info("[LOCAL_SANDBOX] Suppressed FCM push to {} for eventType={} entityType={} entityId={} (no FCM credentials configured)",
                tokenHint,
                message != null ? message.eventType() : null,
                message != null ? message.entityType() : null,
                message != null ? message.entityId() : null);
        return FcmDeliveryResult.sandboxLogged();
    }

    @Override
    public boolean isLive() {
        return false;
    }

    @Override
    public SandboxAdapterStatus adapterStatus() {
        return new SandboxAdapterStatus(
                "fcm_push_notifications",
                "Firebase Cloud Messaging (FCM) Push Gateway",
                "LOCAL_SANDBOX",
                true,
                "DEMO • LOCAL_SANDBOX",
                "No FCM service-account credentials configured; records SKIPPED_NO_TOKEN or SANDBOX_MODE_NO_FCM_CREDENTIALS instead of claiming live device push."
        );
    }
}
