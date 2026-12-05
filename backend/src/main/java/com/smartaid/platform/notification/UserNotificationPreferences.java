package com.smartaid.platform.notification;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.PrePersist;
import jakarta.persistence.PreUpdate;
import jakarta.persistence.Table;
import java.time.Instant;
import java.time.LocalTime;
import java.util.UUID;

@Entity
@Table(name = "user_notification_preferences")
public class UserNotificationPreferences {
    @Id
    @Column(name = "user_id")
    private UUID userId;

    @Column(name = "push_enabled", nullable = false)
    private boolean pushEnabled = true;

    @Column(name = "emergency_sound_enabled", nullable = false)
    private boolean emergencySoundEnabled = true;

    @Column(name = "emergency_vibration_enabled", nullable = false)
    private boolean emergencyVibrationEnabled = true;

    @Column(name = "quiet_hours_enabled", nullable = false)
    private boolean quietHoursEnabled = false;

    @Column(name = "quiet_hours_start")
    private LocalTime quietHoursStart;

    @Column(name = "quiet_hours_end")
    private LocalTime quietHoursEnd;

    @Column(name = "blood_donation_alerts_enabled", nullable = false)
    private boolean bloodDonationAlertsEnabled = true;

    @Column(name = "pharmacy_alerts_enabled", nullable = false)
    private boolean pharmacyAlertsEnabled = true;

    @Column(name = "lab_alerts_enabled", nullable = false)
    private boolean labAlertsEnabled = true;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    protected UserNotificationPreferences() { }

    public UserNotificationPreferences(UUID userId) {
        this.userId = userId;
        this.updatedAt = Instant.now();
    }

    public static UserNotificationPreferences defaults(UUID userId) {
        return new UserNotificationPreferences(userId);
    }

    @PrePersist
    @PreUpdate
    void touch() {
        this.updatedAt = Instant.now();
    }

    public boolean isWithinQuietHours(LocalTime currentTime) {
        if (!quietHoursEnabled || quietHoursStart == null || quietHoursEnd == null || currentTime == null) {
            return false;
        }
        if (quietHoursStart.equals(quietHoursEnd)) {
            return false;
        }
        if (quietHoursStart.isBefore(quietHoursEnd)) {
            return !currentTime.isBefore(quietHoursStart) && currentTime.isBefore(quietHoursEnd);
        }
        return !currentTime.isBefore(quietHoursStart) || currentTime.isBefore(quietHoursEnd);
    }

    public UUID getUserId() { return userId; }
    public boolean isPushEnabled() { return pushEnabled; }
    public void setPushEnabled(boolean pushEnabled) { this.pushEnabled = pushEnabled; }
    public boolean isEmergencySoundEnabled() { return emergencySoundEnabled; }
    public void setEmergencySoundEnabled(boolean emergencySoundEnabled) { this.emergencySoundEnabled = emergencySoundEnabled; }
    public boolean isEmergencyVibrationEnabled() { return emergencyVibrationEnabled; }
    public void setEmergencyVibrationEnabled(boolean emergencyVibrationEnabled) { this.emergencyVibrationEnabled = emergencyVibrationEnabled; }
    public boolean isQuietHoursEnabled() { return quietHoursEnabled; }
    public void setQuietHoursEnabled(boolean quietHoursEnabled) { this.quietHoursEnabled = quietHoursEnabled; }
    public LocalTime getQuietHoursStart() { return quietHoursStart; }
    public void setQuietHoursStart(LocalTime quietHoursStart) { this.quietHoursStart = quietHoursStart; }
    public LocalTime getQuietHoursEnd() { return quietHoursEnd; }
    public void setQuietHoursEnd(LocalTime quietHoursEnd) { this.quietHoursEnd = quietHoursEnd; }
    public boolean isBloodDonationAlertsEnabled() { return bloodDonationAlertsEnabled; }
    public void setBloodDonationAlertsEnabled(boolean bloodDonationAlertsEnabled) { this.bloodDonationAlertsEnabled = bloodDonationAlertsEnabled; }
    public boolean isPharmacyAlertsEnabled() { return pharmacyAlertsEnabled; }
    public void setPharmacyAlertsEnabled(boolean pharmacyAlertsEnabled) { this.pharmacyAlertsEnabled = pharmacyAlertsEnabled; }
    public boolean isLabAlertsEnabled() { return labAlertsEnabled; }
    public void setLabAlertsEnabled(boolean labAlertsEnabled) { this.labAlertsEnabled = labAlertsEnabled; }
    public Instant getUpdatedAt() { return updatedAt; }
}
