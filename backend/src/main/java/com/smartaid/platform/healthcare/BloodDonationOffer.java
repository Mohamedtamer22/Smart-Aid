package com.smartaid.platform.healthcare;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.PrePersist;
import jakarta.persistence.PreUpdate;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "blood_donation_offers")
public class BloodDonationOffer {
    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    @Column(name = "donor_user_id", nullable = false)
    private UUID donorUserId;

    @Column(name = "blood_bank_id")
    private UUID bloodBankId;

    @Column(name = "blood_request_id")
    private UUID bloodRequestId;

    @Column(name = "reported_blood_group", nullable = false, length = 8)
    private String reportedBloodGroup;

    @Column(name = "units_offered", nullable = false)
    private int unitsOffered = 1;

    @Column(nullable = false, length = 32)
    private String status = "OFFERED";

    @Column(name = "appointment_at")
    private Instant appointmentAt;

    @Column(name = "staff_notes", length = 500)
    private String staffNotes;

    @Column(name = "verified_by")
    private UUID verifiedBy;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    protected BloodDonationOffer() { }

    public BloodDonationOffer(
            UUID donorUserId,
            UUID bloodBankId,
            UUID bloodRequestId,
            String reportedBloodGroup,
            int unitsOffered,
            Instant appointmentAt
    ) {
        this.donorUserId = donorUserId;
        this.bloodBankId = bloodBankId;
        this.bloodRequestId = bloodRequestId;
        this.reportedBloodGroup = reportedBloodGroup;
        this.unitsOffered = unitsOffered;
        this.status = "OFFERED";
        this.appointmentAt = appointmentAt;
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

    public UUID getId() { return id; }
    public UUID getDonorUserId() { return donorUserId; }
    public UUID getBloodBankId() { return bloodBankId; }
    public void setBloodBankId(UUID bloodBankId) { this.bloodBankId = bloodBankId; }
    public UUID getBloodRequestId() { return bloodRequestId; }
    public String getReportedBloodGroup() { return reportedBloodGroup; }
    public int getUnitsOffered() { return unitsOffered; }
    public String getStatus() { return status; }
    public void setStatus(String status) { this.status = status; }
    public Instant getAppointmentAt() { return appointmentAt; }
    public void setAppointmentAt(Instant appointmentAt) { this.appointmentAt = appointmentAt; }
    public String getStaffNotes() { return staffNotes; }
    public void setStaffNotes(String staffNotes) { this.staffNotes = staffNotes; }
    public UUID getVerifiedBy() { return verifiedBy; }
    public void setVerifiedBy(UUID verifiedBy) { this.verifiedBy = verifiedBy; }
    public Instant getCreatedAt() { return createdAt; }
    public Instant getUpdatedAt() { return updatedAt; }
}
