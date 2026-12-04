package com.smartaid.platform.healthcare;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.PrePersist;
import jakarta.persistence.PreUpdate;
import jakarta.persistence.Table;
import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

@Entity
@Table(name = "blood_donor_profiles")
public class BloodDonorProfile {
    @Id
    @Column(name = "user_id")
    private UUID userId;

    @Column(name = "reported_blood_group", nullable = false, length = 8)
    private String reportedBloodGroup;

    @Column(nullable = false)
    private boolean available = false;

    @Column(name = "last_donation_date")
    private LocalDate lastDonationDate;

    private Double latitude;
    private Double longitude;

    @Column(name = "eligibility_disclaimer_accepted", nullable = false)
    private boolean eligibilityDisclaimerAccepted = false;

    @Column(length = 500)
    private String notes;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    protected BloodDonorProfile() { }

    public BloodDonorProfile(UUID userId, String reportedBloodGroup, boolean available, boolean eligibilityDisclaimerAccepted) {
        this.userId = userId;
        this.reportedBloodGroup = reportedBloodGroup;
        this.available = available;
        this.eligibilityDisclaimerAccepted = eligibilityDisclaimerAccepted;
    }

    @PrePersist
    void created() {
        Instant now = Instant.now();
        if (createdAt == null) createdAt = now;
        updatedAt = now;
    }

    @PreUpdate
    void updated() {
        updatedAt = Instant.now();
    }

    public UUID getUserId() { return userId; }
    public String getReportedBloodGroup() { return reportedBloodGroup; }
    public void setReportedBloodGroup(String reportedBloodGroup) { this.reportedBloodGroup = reportedBloodGroup; }
    public boolean isAvailable() { return available; }
    public void setAvailable(boolean available) { this.available = available; }
    public LocalDate getLastDonationDate() { return lastDonationDate; }
    public void setLastDonationDate(LocalDate lastDonationDate) { this.lastDonationDate = lastDonationDate; }
    public Double getLatitude() { return latitude; }
    public void setLatitude(Double latitude) { this.latitude = latitude; }
    public Double getLongitude() { return longitude; }
    public void setLongitude(Double longitude) { this.longitude = longitude; }
    public boolean isEligibilityDisclaimerAccepted() { return eligibilityDisclaimerAccepted; }
    public void setEligibilityDisclaimerAccepted(boolean eligibilityDisclaimerAccepted) { this.eligibilityDisclaimerAccepted = eligibilityDisclaimerAccepted; }
    public String getNotes() { return notes; }
    public void setNotes(String notes) { this.notes = notes; }
    public Instant getCreatedAt() { return createdAt; }
    public Instant getUpdatedAt() { return updatedAt; }
}
