package com.smartaid.platform.notification;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.smartaid.platform.common.SandboxAdapterStatus;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.security.KeyFactory;
import java.security.PrivateKey;
import java.security.Signature;
import java.security.spec.PKCS8EncodedKeySpec;
import java.time.Duration;
import java.time.Instant;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/**
 * Live Firebase Cloud Messaging HTTP v1 adapter backed by Google Service Account OAuth2 JWT assertions.
 * Enabled only when valid service-account credentials are configured on the host.
 */
public class FirebaseFcmPushAdapter implements FcmPushAdapter {
    private static final Logger log = LoggerFactory.getLogger(FirebaseFcmPushAdapter.class);
    private static final String DEFAULT_TOKEN_URI = "https://oauth2.googleapis.com/token";
    private static final String FCM_SCOPE = "https://www.googleapis.com/auth/firebase.messaging";

    private final String projectId;
    private final String clientEmail;
    private final PrivateKey privateKey;
    private final String tokenUri;
    private final String fcmEndpointUrl;
    private final HttpClient httpClient;
    private final ObjectMapper objectMapper;

    private volatile String cachedAccessToken;
    private volatile Instant tokenExpiresAt = Instant.EPOCH;

    public FirebaseFcmPushAdapter(
            String projectId,
            String clientEmail,
            String privateKeyPem,
            String tokenUri,
            ObjectMapper objectMapper
    ) {
        this(
                projectId,
                clientEmail,
                parsePrivateKey(privateKeyPem),
                tokenUri != null && !tokenUri.isBlank() ? tokenUri : DEFAULT_TOKEN_URI,
                "https://fcm.googleapis.com/v1/projects/" + projectId + "/messages:send",
                HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build(),
                objectMapper
        );
    }

    FirebaseFcmPushAdapter(
            String projectId,
            String clientEmail,
            PrivateKey privateKey,
            String tokenUri,
            String fcmEndpointUrl,
            HttpClient httpClient,
            ObjectMapper objectMapper
    ) {
        this.projectId = projectId;
        this.clientEmail = clientEmail;
        this.privateKey = privateKey;
        this.tokenUri = tokenUri;
        this.fcmEndpointUrl = fcmEndpointUrl;
        this.httpClient = httpClient;
        this.objectMapper = objectMapper;
    }

    @Override
    public FcmDeliveryResult send(FcmPushMessage message) {
        if (message == null || message.fcmToken() == null || message.fcmToken().isBlank()) {
            return FcmDeliveryResult.permanentTokenInvalid("FCM token is missing");
        }
        try {
            String accessToken = getOrRefreshAccessToken();
            Map<String, Object> payload = buildV1Payload(message);
            String jsonBody = objectMapper.writeValueAsString(payload);

            HttpRequest request = HttpRequest.newBuilder()
                    .uri(URI.create(fcmEndpointUrl))
                    .timeout(Duration.ofSeconds(8))
                    .header("Authorization", "Bearer " + accessToken)
                    .header("Content-Type", "application/json; charset=UTF-8")
                    .POST(HttpRequest.BodyPublishers.ofString(jsonBody, StandardCharsets.UTF_8))
                    .build();

            HttpResponse<String> response = httpClient.send(request, HttpResponse.BodyHandlers.ofString(StandardCharsets.UTF_8));
            int status = response.statusCode();
            String body = response.body() != null ? response.body() : "";

            if (status >= 200 && status < 300) {
                JsonNode root = body.isBlank() ? null : objectMapper.readTree(body);
                String msgName = root != null && root.hasNonNull("name") ? root.get("name").asText() : "fcm-sent";
                return FcmDeliveryResult.delivered(msgName);
            }

            if (status == 401) {
                this.cachedAccessToken = null;
                this.tokenExpiresAt = Instant.EPOCH;
                return FcmDeliveryResult.retryableFailure("FCM HTTP 401 unauthorized; token cache cleared");
            }

            if (status == 404 || isPermanentTokenError(status, body)) {
                return FcmDeliveryResult.permanentTokenInvalid("FCM permanent token error (" + status + "): " + truncate(body, 300));
            }

            return FcmDeliveryResult.retryableFailure("FCM HTTP " + status + ": " + truncate(body, 300));
        } catch (InterruptedException interrupted) {
            Thread.currentThread().interrupt();
            return FcmDeliveryResult.retryableFailure("FCM dispatch interrupted");
        } catch (Exception ex) {
            log.warn("FCM HTTP v1 send error: {}", ex.getMessage());
            return FcmDeliveryResult.retryableFailure("FCM error: " + truncate(ex.getMessage(), 300));
        }
    }

    @Override
    public boolean isLive() {
        return true;
    }

    @Override
    public SandboxAdapterStatus adapterStatus() {
        return new SandboxAdapterStatus(
                "fcm_push_notifications",
                "Firebase Cloud Messaging (FCM) Push Gateway",
                "LIVE_FCM",
                false,
                "LIVE • FCM_HTTP_V1",
                "Connected to Firebase Cloud Messaging HTTP v1 for project '" + projectId + "' with zero-PHI push payloads."
        );
    }

    private Map<String, Object> buildV1Payload(FcmPushMessage message) {
        Map<String, Object> notification = new LinkedHashMap<>();
        notification.put("title", message.title());
        notification.put("body", message.body());

        Map<String, Object> androidNotification = new LinkedHashMap<>();
        androidNotification.put("channel_id", message.androidChannelId());
        if (message.emergencySoundEnabled()) {
            androidNotification.put("sound", "default");
        }

        Map<String, Object> android = new LinkedHashMap<>();
        boolean highPriority = "CRITICAL".equalsIgnoreCase(message.priority()) || "HIGH".equalsIgnoreCase(message.priority());
        android.put("priority", highPriority ? "HIGH" : "NORMAL");
        android.put("notification", androidNotification);

        Map<String, Object> msgObj = new LinkedHashMap<>();
        msgObj.put("token", message.fcmToken());
        msgObj.put("notification", notification);
        msgObj.put("data", message.toSafeDataMap());
        msgObj.put("android", android);

        return Map.of("message", msgObj);
    }

    private synchronized String getOrRefreshAccessToken() throws Exception {
        Instant now = Instant.now();
        if (cachedAccessToken != null && now.plusSeconds(60).isBefore(tokenExpiresAt)) {
            return cachedAccessToken;
        }
        String assertion = createJwtAssertion(now);
        String form = "grant_type=" + URLEncoder.encode("urn:ietf:params:oauth:grant-type:jwt-bearer", StandardCharsets.UTF_8)
                + "&assertion=" + URLEncoder.encode(assertion, StandardCharsets.UTF_8);

        HttpRequest request = HttpRequest.newBuilder()
                .uri(URI.create(tokenUri))
                .timeout(Duration.ofSeconds(8))
                .header("Content-Type", "application/x-www-form-urlencoded")
                .POST(HttpRequest.BodyPublishers.ofString(form, StandardCharsets.UTF_8))
                .build();

        HttpResponse<String> response = httpClient.send(request, HttpResponse.BodyHandlers.ofString(StandardCharsets.UTF_8));
        if (response.statusCode() < 200 || response.statusCode() >= 300) {
            throw new IllegalStateException("Google OAuth2 token endpoint returned HTTP " + response.statusCode());
        }
        JsonNode json = objectMapper.readTree(response.body());
        String token = json.path("access_token").asText(null);
        if (token == null || token.isBlank()) {
            throw new IllegalStateException("Google OAuth2 response omitted access_token");
        }
        long expiresIn = json.path("expires_in").asLong(3600L);
        this.cachedAccessToken = token;
        this.tokenExpiresAt = now.plusSeconds(Math.max(120L, expiresIn));
        return token;
    }

    private String createJwtAssertion(Instant now) throws Exception {
        Base64.Encoder urlEnc = Base64.getUrlEncoder().withoutPadding();
        String headerJson = objectMapper.writeValueAsString(Map.of("alg", "RS256", "typ", "JWT"));
        long iat = now.getEpochSecond();
        Map<String, Object> claims = new LinkedHashMap<>();
        claims.put("iss", clientEmail);
        claims.put("scope", FCM_SCOPE);
        claims.put("aud", tokenUri);
        claims.put("iat", iat);
        claims.put("exp", iat + 3600);
        String claimsJson = objectMapper.writeValueAsString(claims);

        String signingInput = urlEnc.encodeToString(headerJson.getBytes(StandardCharsets.UTF_8))
                + "."
                + urlEnc.encodeToString(claimsJson.getBytes(StandardCharsets.UTF_8));

        Signature signature = Signature.getInstance("SHA256withRSA");
        signature.initSign(privateKey);
        signature.update(signingInput.getBytes(StandardCharsets.UTF_8));
        String sig = urlEnc.encodeToString(signature.sign());
        return signingInput + "." + sig;
    }

    private boolean isPermanentTokenError(int status, String body) {
        if (status != 400 && status != 403 && status != 404) {
            return false;
        }
        String upper = body.toUpperCase();
        return upper.contains("UNREGISTERED")
                || upper.contains("INVALID_ARGUMENT")
                || upper.contains("SENDER_ID_MISMATCH");
    }

    static PrivateKey parsePrivateKey(String pem) {
        if (pem == null || pem.isBlank()) {
            throw new IllegalArgumentException("Service account private_key is missing");
        }
        try {
            String normalized = pem
                    .replace("\\n", "\n")
                    .replace("-----BEGIN PRIVATE KEY-----", "")
                    .replace("-----END PRIVATE KEY-----", "")
                    .replaceAll("\\s+", "");
            byte[] der = Base64.getDecoder().decode(normalized);
            PKCS8EncodedKeySpec spec = new PKCS8EncodedKeySpec(der);
            return KeyFactory.getInstance("RSA").generatePrivate(spec);
        } catch (Exception ex) {
            throw new IllegalArgumentException("Failed to parse RSA PKCS#8 private key for FCM", ex);
        }
    }

    private static String truncate(String val, int maxLen) {
        if (val == null) return "";
        return val.length() <= maxLen ? val : val.substring(0, maxLen);
    }
}
