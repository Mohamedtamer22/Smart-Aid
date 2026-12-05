package com.smartaid.platform.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties("smartaid.routing")
public record RoutingProperties(
        Boolean osrmEnabled,
        String osrmBaseUrl,
        Integer timeoutMs
) {
    public boolean isOsrmEnabled() {
        return osrmEnabled == null || osrmEnabled;
    }

    public String effectiveOsrmBaseUrl() {
        if (osrmBaseUrl == null || osrmBaseUrl.isBlank()) {
            return "https://router.project-osrm.org";
        }
        String trimmed = osrmBaseUrl.trim();
        return trimmed.endsWith("/") ? trimmed.substring(0, trimmed.length() - 1) : trimmed;
    }

    public int effectiveTimeoutMs() {
        return timeoutMs != null && timeoutMs > 0 ? timeoutMs : 2500;
    }
}
