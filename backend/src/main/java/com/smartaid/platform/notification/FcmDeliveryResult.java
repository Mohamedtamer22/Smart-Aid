package com.smartaid.platform.notification;

public record FcmDeliveryResult(
        Outcome outcome,
        String providerMessageId,
        String errorMessage
) {
    public enum Outcome {
        DELIVERED,
        RETRYABLE_FAILURE,
        PERMANENT_TOKEN_INVALID,
        SANDBOX_LOGGED
    }

    public static FcmDeliveryResult delivered(String providerMessageId) {
        return new FcmDeliveryResult(Outcome.DELIVERED, providerMessageId, null);
    }

    public static FcmDeliveryResult retryableFailure(String errorMessage) {
        return new FcmDeliveryResult(Outcome.RETRYABLE_FAILURE, null, errorMessage);
    }

    public static FcmDeliveryResult permanentTokenInvalid(String errorMessage) {
        return new FcmDeliveryResult(Outcome.PERMANENT_TOKEN_INVALID, null, errorMessage);
    }

    public static FcmDeliveryResult sandboxLogged() {
        return new FcmDeliveryResult(Outcome.SANDBOX_LOGGED, "SANDBOX_LOGGED", "SANDBOX_MODE_NO_FCM_CREDENTIALS");
    }
}
