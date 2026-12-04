package com.smartaid.platform.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties("smartaid.fcm")
public record FcmProperties(
        Boolean enabled,
        String credentialsPath,
        String projectId
) {
    public boolean isEnabled() {
        return enabled == null || enabled;
    }
}
