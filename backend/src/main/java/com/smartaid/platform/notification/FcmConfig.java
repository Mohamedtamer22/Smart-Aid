package com.smartaid.platform.notification;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.smartaid.platform.config.FcmProperties;
import java.nio.file.Files;
import java.nio.file.Path;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
public class FcmConfig {
    private static final Logger log = LoggerFactory.getLogger(FcmConfig.class);

    @Bean
    public FcmPushAdapter fcmPushAdapter(FcmProperties properties, ObjectMapper objectMapper) {
        if (properties == null || !properties.isEnabled()) {
            log.info("FCM push adapter disabled by configuration; using SandboxFcmPushAdapter (LOCAL_SANDBOX).");
            return new SandboxFcmPushAdapter();
        }
        String credentialsPath = properties.credentialsPath();
        if (credentialsPath == null || credentialsPath.isBlank()) {
            log.info("FCM_CREDENTIALS_PATH not configured; using SandboxFcmPushAdapter (LOCAL_SANDBOX).");
            return new SandboxFcmPushAdapter();
        }
        Path path = Path.of(credentialsPath.trim());
        if (!Files.isRegularFile(path) || !Files.isReadable(path)) {
            log.warn("FCM credentials file '{}' does not exist or is unreadable; falling back to SandboxFcmPushAdapter (LOCAL_SANDBOX).", path);
            return new SandboxFcmPushAdapter();
        }
        try {
            JsonNode json = objectMapper.readTree(Files.readString(path));
            String projectId = (properties.projectId() != null && !properties.projectId().isBlank())
                    ? properties.projectId().trim()
                    : json.path("project_id").asText(null);
            String clientEmail = json.path("client_email").asText(null);
            String privateKeyPem = json.path("private_key").asText(null);
            String tokenUri = json.path("token_uri").asText(null);

            if (projectId == null || projectId.isBlank() || clientEmail == null || clientEmail.isBlank()
                    || privateKeyPem == null || privateKeyPem.isBlank()) {
                log.warn("FCM credentials file '{}' is missing required service-account fields; falling back to SandboxFcmPushAdapter.", path);
                return new SandboxFcmPushAdapter();
            }

            log.info("Initializing FirebaseFcmPushAdapter (LIVE_FCM) for project '{}'.", projectId);
            return new FirebaseFcmPushAdapter(projectId, clientEmail, privateKeyPem, tokenUri, objectMapper);
        } catch (Exception ex) {
            log.warn("Failed to initialize FirebaseFcmPushAdapter from '{}'; falling back to SandboxFcmPushAdapter: {}",
                    path, ex.getMessage());
            return new SandboxFcmPushAdapter();
        }
    }
}
