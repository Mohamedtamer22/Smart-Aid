package com.smartaid.platform.notification;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import org.junit.jupiter.api.Test;

class FirebaseFcmPushAdapterTest {

    @Test
    @SuppressWarnings("unchecked")
    void handlesDelivered_retryableFailure_andPermanentTokenInvalid() throws Exception {
        KeyPairGenerator gen = KeyPairGenerator.getInstance("RSA");
        gen.initialize(2048);
        KeyPair pair = gen.generateKeyPair();

        HttpClient httpClient = mock(HttpClient.class);
        HttpResponse<String> oauthResp = mock(HttpResponse.class);
        when(oauthResp.statusCode()).thenReturn(200);
        when(oauthResp.body()).thenReturn("{\"access_token\":\"ya29.test\",\"expires_in\":3600}");

        HttpResponse<String> fcmOk = mock(HttpResponse.class);
        when(fcmOk.statusCode()).thenReturn(200);
        when(fcmOk.body()).thenReturn("{\"name\":\"projects/smartaid/messages/123\"}");

        HttpResponse<String> fcm503 = mock(HttpResponse.class);
        when(fcm503.statusCode()).thenReturn(503);
        when(fcm503.body()).thenReturn("{\"error\":{\"status\":\"UNAVAILABLE\"}}");

        HttpResponse<String> fcmUnregistered = mock(HttpResponse.class);
        when(fcmUnregistered.statusCode()).thenReturn(404);
        when(fcmUnregistered.body()).thenReturn("{\"error\":{\"status\":\"NOT_FOUND\",\"details\":[{\"errorCode\":\"UNREGISTERED\"}]}}");

        when(httpClient.send(any(HttpRequest.class), any(HttpResponse.BodyHandler.class)))
                .thenReturn(oauthResp, fcmOk, fcm503, fcmUnregistered);

        FirebaseFcmPushAdapter adapter = new FirebaseFcmPushAdapter(
                "smartaid",
                "sa@smartaid.iam.gserviceaccount.com",
                pair.getPrivate(),
                "https://oauth2.googleapis.com/token",
                "https://fcm.googleapis.com/v1/projects/smartaid/messages:send",
                httpClient,
                new ObjectMapper()
        );

        assertTrue(adapter.isLive());
        assertEquals("LIVE_FCM", adapter.adapterStatus().mode());
        assertFalse(adapter.adapterStatus().simulated());

        FcmPushMessage msg = new FcmPushMessage(
                "tok-1", "SOS", "Emergency alert", "n1", "SOS_CREATED",
                "INCIDENT", "inc-1", "/emergencies/inc-1", "CRITICAL",
                ZeroPhiPushSanitizer.CHANNEL_EMERGENCY_CRITICAL, true, true);

        FcmDeliveryResult r1 = adapter.send(msg);
        assertEquals(FcmDeliveryResult.Outcome.DELIVERED, r1.outcome());
        assertEquals("projects/smartaid/messages/123", r1.providerMessageId());

        FcmDeliveryResult r2 = adapter.send(msg);
        assertEquals(FcmDeliveryResult.Outcome.RETRYABLE_FAILURE, r2.outcome());

        FcmDeliveryResult r3 = adapter.send(msg);
        assertEquals(FcmDeliveryResult.Outcome.PERMANENT_TOKEN_INVALID, r3.outcome());
    }
}
