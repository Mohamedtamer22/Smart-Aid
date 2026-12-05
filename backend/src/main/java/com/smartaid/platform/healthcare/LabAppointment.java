package com.smartaid.platform.healthcare;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

@Entity
@Table(name = "lab_appointments")
public class LabAppointment {
    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    @Column(name = "user_id", nullable = false)
    private UUID userId;

    @Column(name = "laboratory_id", nullable = false)
    private UUID laboratoryId;

    @Column(name = "lab_service_id", nullable = false)
    private UUID labServiceId;

    @Column(name = "scheduled_at", nullable = false)
    private Instant scheduledAt;

    @Column(nullable = false, length = 32)
    private String status = "BOOKED";

    @Column(name = "result_summary")
    private String resultSummary;

    @Column(name = "home_collection", nullable = false)
    private boolean homeCollection = false;

    @Column(name = "collection_address", length = 255)
    private String collectionAddress;

    @Column(name = "result_file_url", length = 500)
    private String resultFileUrl;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "result_metrics", columnDefinition = "jsonb")
    private Map<String, Object> resultMetrics;

    @Column(name = "clinician_disclaimer", length = 500)
    private String clinicianDisclaimer;

    @Column(name = "verified_by")
    private UUID verifiedBy;

    @Column(name = "completed_at")
    private Instant completedAt;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt = Instant.now();

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt = Instant.now();

    public LabAppointment() { }

    public LabAppointment(UUID userId, UUID laboratoryId, UUID labServiceId, Instant scheduledAt) {
        this.userId = userId;
        this.laboratoryId = laboratoryId;
        this.labServiceId = labServiceId;
        this.scheduledAt = scheduledAt != null ? scheduledAt : Instant.now().plusSeconds(3600);
        this.status = "BOOKED";
        this.createdAt = Instant.now();
        this.updatedAt = Instant.now();
    }

    public UUID getId() { return id; }
    public UUID getUserId() { return userId; }
    public UUID getLaboratoryId() { return laboratoryId; }
    public UUID getLabServiceId() { return labServiceId; }
    public Instant getScheduledAt() { return scheduledAt; }
    public String getStatus() { return status; }
    public void setStatus(String status) { this.status = status; this.updatedAt = Instant.now(); }
    public String getResultSummary() { return resultSummary; }
    public void setResultSummary(String resultSummary) { this.resultSummary = resultSummary; this.updatedAt = Instant.now(); }
    public boolean isHomeCollection() { return homeCollection; }
    public void setHomeCollection(boolean homeCollection) { this.homeCollection = homeCollection; }
    public String getCollectionAddress() { return collectionAddress; }
    public void setCollectionAddress(String collectionAddress) { this.collectionAddress = collectionAddress; }
    public String getResultFileUrl() { return resultFileUrl; }
    public void setResultFileUrl(String resultFileUrl) { this.resultFileUrl = resultFileUrl; }
    public Map<String, Object> getResultMetrics() { return resultMetrics; }
    public void setResultMetrics(Map<String, Object> resultMetrics) { this.resultMetrics = resultMetrics; }
    public String getClinicianDisclaimer() { return clinicianDisclaimer; }
    public void setClinicianDisclaimer(String clinicianDisclaimer) { this.clinicianDisclaimer = clinicianDisclaimer; }
    public UUID getVerifiedBy() { return verifiedBy; }
    public void setVerifiedBy(UUID verifiedBy) { this.verifiedBy = verifiedBy; }
    public Instant getCompletedAt() { return completedAt; }
    public void setCompletedAt(Instant completedAt) { this.completedAt = completedAt; }
    public Instant getCreatedAt() { return createdAt; }
    public Instant getUpdatedAt() { return updatedAt; }
}
