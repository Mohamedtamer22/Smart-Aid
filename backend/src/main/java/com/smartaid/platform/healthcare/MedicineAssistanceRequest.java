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
@Table(name = "medicine_assistance_requests")
public class MedicineAssistanceRequest {
    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    @Column(name = "beneficiary_user_id", nullable = false)
    private UUID beneficiaryUserId;

    @Column(name = "pharmacy_id")
    private UUID pharmacyId;

    @Column(name = "medicine_id")
    private UUID medicineId;

    @Column(name = "requested_medicine_name", nullable = false, length = 160)
    private String requestedMedicineName;

    @Column(name = "quantity_requested", nullable = false)
    private int quantityRequested = 1;

    @Column(name = "prescription_reference", length = 500)
    private String prescriptionReference;

    @Column(name = "justification_notes", length = 1000)
    private String justificationNotes;

    @Column(nullable = false, length = 32)
    private String status = "PENDING";

    @Column(name = "allocated_donation_id")
    private UUID allocatedDonationId;

    @Column(name = "reviewed_by")
    private UUID reviewedBy;

    @Column(name = "review_notes", length = 500)
    private String reviewNotes;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    protected MedicineAssistanceRequest() { }

    public MedicineAssistanceRequest(
            UUID beneficiaryUserId,
            UUID pharmacyId,
            UUID medicineId,
            String requestedMedicineName,
            int quantityRequested,
            String prescriptionReference,
            String justificationNotes
    ) {
        this.beneficiaryUserId = beneficiaryUserId;
        this.pharmacyId = pharmacyId;
        this.medicineId = medicineId;
        this.requestedMedicineName = requestedMedicineName;
        this.quantityRequested = Math.max(1, quantityRequested);
        this.prescriptionReference = prescriptionReference;
        this.justificationNotes = justificationNotes;
        this.status = "PENDING";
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
    public UUID getBeneficiaryUserId() { return beneficiaryUserId; }
    public UUID getPharmacyId() { return pharmacyId; }
    public void setPharmacyId(UUID pharmacyId) { this.pharmacyId = pharmacyId; }
    public UUID getMedicineId() { return medicineId; }
    public String getRequestedMedicineName() { return requestedMedicineName; }
    public int getQuantityRequested() { return quantityRequested; }
    public String getPrescriptionReference() { return prescriptionReference; }
    public String getJustificationNotes() { return justificationNotes; }
    public String getStatus() { return status; }
    public void setStatus(String status) { this.status = status; }
    public UUID getAllocatedDonationId() { return allocatedDonationId; }
    public void setAllocatedDonationId(UUID allocatedDonationId) { this.allocatedDonationId = allocatedDonationId; }
    public UUID getReviewedBy() { return reviewedBy; }
    public void setReviewedBy(UUID reviewedBy) { this.reviewedBy = reviewedBy; }
    public String getReviewNotes() { return reviewNotes; }
    public void setReviewNotes(String reviewNotes) { this.reviewNotes = reviewNotes; }
    public Instant getCreatedAt() { return createdAt; }
    public Instant getUpdatedAt() { return updatedAt; }
}
