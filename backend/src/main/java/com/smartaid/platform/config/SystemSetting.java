package com.smartaid.platform.config;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

@Entity
@Table(name = "system_settings")
public class SystemSetting {
    @Id
    @Column(name = "setting_key", length = 100)
    private String settingKey;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "setting_value", nullable = false, columnDefinition = "jsonb")
    private Map<String, Object> settingValue = new LinkedHashMap<>();

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt = Instant.now();

    protected SystemSetting() { }

    public SystemSetting(String settingKey, Map<String, Object> settingValue) {
        this.settingKey = settingKey;
        this.settingValue = settingValue != null ? new LinkedHashMap<>(settingValue) : new LinkedHashMap<>();
        this.updatedAt = Instant.now();
    }

    public String getSettingKey() { return settingKey; }
    public Map<String, Object> getSettingValue() { return settingValue; }
    public Instant getUpdatedAt() { return updatedAt; }
}
