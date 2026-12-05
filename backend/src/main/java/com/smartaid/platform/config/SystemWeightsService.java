package com.smartaid.platform.config;

import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

@Service
public class SystemWeightsService {
    private static final Logger log = LoggerFactory.getLogger(SystemWeightsService.class);
    public static final String SMART_DISPATCH_KEY = "smart_dispatch.weights";
    public static final String SMART_ER_KEY = "smart_er.weights";

    private static final DispatchWeights DEFAULT_DISPATCH = new DispatchWeights(0.45, 0.25, 0.20, 0.10);

    private final SystemSettingRepository settings;
    private final SmartErProperties smartErDefaults;

    public SystemWeightsService(SystemSettingRepository settings, SmartErProperties smartErDefaults) {
        this.settings = settings;
        this.smartErDefaults = smartErDefaults != null
                ? smartErDefaults
                : new SmartErProperties(0.30, 0.30, 0.25, 0.15);
    }

    public DispatchWeights smartDispatchWeights() {
        try {
            return settings.findById(SMART_DISPATCH_KEY)
                    .map(SystemSetting::getSettingValue)
                    .map(this::parseDispatchWeights)
                    .orElse(DEFAULT_DISPATCH);
        } catch (RuntimeException ex) {
            log.warn("Unable to load {} from system_settings; using fallback weights: {}", SMART_DISPATCH_KEY, ex.getMessage());
            return DEFAULT_DISPATCH;
        }
    }

    public SmartErProperties smartErWeights() {
        try {
            return settings.findById(SMART_ER_KEY)
                    .map(SystemSetting::getSettingValue)
                    .map(this::parseSmartErWeights)
                    .orElse(smartErDefaults);
        } catch (RuntimeException ex) {
            log.warn("Unable to load {} from system_settings; using fallback weights: {}", SMART_ER_KEY, ex.getMessage());
            return smartErDefaults;
        }
    }

    private DispatchWeights parseDispatchWeights(Map<String, Object> raw) {
        if (raw == null || raw.isEmpty()) {
            return DEFAULT_DISPATCH;
        }
        double distance = numberOrDefault(raw.get("distance"), DEFAULT_DISPATCH.distance());
        double eta = numberOrDefault(raw.get("eta"), DEFAULT_DISPATCH.eta());
        double skills = numberOrDefault(raw.get("skills"), DEFAULT_DISPATCH.skills());
        double certification = numberOrDefault(raw.get("certification"), DEFAULT_DISPATCH.certification());
        DispatchWeights candidate = new DispatchWeights(distance, eta, skills, certification);
        return candidate.isValid() ? candidate : DEFAULT_DISPATCH;
    }

    private SmartErProperties parseSmartErWeights(Map<String, Object> raw) {
        if (raw == null || raw.isEmpty()) {
            return smartErDefaults;
        }
        double travelTime = numberOrDefault(raw.get("travelTime"), smartErDefaults.travelTimeWeight());
        double capability = numberOrDefault(raw.get("capability"), smartErDefaults.capabilityWeight());
        double specialty = numberOrDefault(raw.get("specialty"), smartErDefaults.specialtyWeight());
        double congestion = numberOrDefault(raw.get("congestion"), smartErDefaults.congestionWeight());
        if (travelTime < 0 || capability < 0 || specialty < 0 || congestion < 0
                || !Double.isFinite(travelTime) || !Double.isFinite(capability)
                || !Double.isFinite(specialty) || !Double.isFinite(congestion)
                || (travelTime + capability + specialty + congestion) <= 0.0) {
            return smartErDefaults;
        }
        return new SmartErProperties(travelTime, capability, specialty, congestion);
    }

    private double numberOrDefault(Object raw, double fallback) {
        if (raw instanceof Number num) {
            double val = num.doubleValue();
            return Double.isFinite(val) && val >= 0 ? val : fallback;
        }
        if (raw instanceof String str) {
            try {
                double val = Double.parseDouble(str.trim());
                return Double.isFinite(val) && val >= 0 ? val : fallback;
            } catch (NumberFormatException ignored) {
                return fallback;
            }
        }
        return fallback;
    }

    public record DispatchWeights(double distance, double eta, double skills, double certification) {
        public double totalWeight() {
            return distance + eta + skills + certification;
        }

        public boolean isValid() {
            return Double.isFinite(distance) && distance >= 0
                    && Double.isFinite(eta) && eta >= 0
                    && Double.isFinite(skills) && skills >= 0
                    && Double.isFinite(certification) && certification >= 0
                    && totalWeight() > 0.0;
        }
    }
}
