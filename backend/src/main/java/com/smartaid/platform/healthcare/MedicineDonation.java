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
import java.time.LocalDate;
import java.util.UUID;

@Entity
@Table(name = "medicine_donations")
public class MedicineDonation {
    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    @Column(name = "donor_user_id", nullable = false)
    private UUID donorUserId;

    @Column(name = "pharmacy_id", nullable = false)
    private UUID pharmacyId;

    @Column(name = "medicine_id")
    private UUID medicineId;

    @Column(name = "medicine_name", nullable = false, length = 160)
    private String medicineName;

    @Column(name = "active_ingredient", length = 160)
    private String activeIngredient;

    @Column(name = "dosage_form", length = 64)
    private String dosageForm;

    @Column(length = 64)
    private String strength;

    @Column(nullable = false)
    private int quantity;

    @Column(name = "allocated_quantity", nullable = false)
    private int allocatedQuantity = 0;

    @Column(name = "batch_number", length = 64)
    private String batchNumber;

    @Column(name = "expiry_date", nullable = false)
    private LocalDate expiryDate;

    @Column(name = "sealed_packaging_confirmed", nullable = false)
    private boolean sealedPackagingConfirmed = false;

    @Column(name = "is_prescription_medicine", nullable = false)
    private boolean isPrescriptionMedicine = false;

    @Column(nullable = false, length = 32)
    private String status = "SUBMITTED";

    @Column(name = "rejection_reason", length = 500)
    private String rejectionReason;

    @Column(name = "reviewed_by")
    private UUID reviewedBy;

    @Column(name = "reviewed_at")
    private Instant reviewedAt;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    protected MedicineDonation() { }

    public MedicineDonation(
            UUID donorUserId,
            UUID pharmacyId,
            UUID medicineId,
            String medicineName,
            String activeIngredient,
            String dosageForm,
            String strength,
            int quantity,
            String batchNumber,
            LocalDate expiryDate,
            boolean sealedPackagingConfirmed,
            boolean isPrescriptionMedicine
    ) {
        this.donorUserId = donorUserId;
        this.pharmacyId = pharmacyId;
        this.medicineId = medicineId;
        this.medicineName = medicineName;
        this.activeIngredient = activeIngredient;
        this.dosageForm = dosageForm;
        this.strength = strength;
        this.quantity = quantity;
        this.allocatedQuantity = 0;
        this.batchNumber = batchNumber;
        this.expiryDate = expiryDate;
        this.sealedPackagingConfirmed = sealedPackagingConfirmed;
        this.isPrescriptionMedicine = isPrescriptionMedicine;
        this.status = "SUBMITTED";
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
    public UUID getPharmacyId() { return pharmacyId; }
    public UUID getMedicineId() { return medicineId; }
    public String getMedicineName() { return medicineName; }
    public String getActiveIngredient() { return activeIngredient; }
    public String getDosageForm() { return dosageForm; }
    public String getStrength() { return strength; }
    public int getQuantity() { return quantity; }
    public int getAllocatedQuantity() { return allocatedQuantity; }
    public void setAllocatedQuantity(int allocatedQuantity) { this.allocatedQuantity = allocatedQuantity; }
    public int getRemainingQuantity() { return Math.max(0, quantity - allocatedQuantity); }
    public String getBatchNumber() { return batchNumber; }
    public LocalDate getExpiryDate() { return expiryDate; }
    public boolean isSealedPackagingConfirmed() { return sealedPackagingConfirmed; }
    public boolean isPrescriptionMedicine() { return isPrescriptionMedicine; }
    public String getStatus() { return status; }
    public void setStatus(String status) { this.status = status; }
    public String getRejectionReason() { return rejectionReason; }
    public void setRejectionReason(String rejectionReason) { this.rejectionReason = rejectionReason; }
    public UUID getReviewedBy() { return reviewedBy; }
    public void setReviewedBy(UUID reviewedBy) { this.reviewedBy = reviewedBy; }
    public Instant getReviewedAt() { return reviewedAt; }
    public void setReviewedAt(Instant reviewedAt) { this.reviewedAt = reviewedAt; }
    public Instant getCreatedAt() { return createdAt; }
    public Instant getUpdatedAt() { return updatedAt; }
}
