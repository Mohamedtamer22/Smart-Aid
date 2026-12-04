package com.smartaid.platform.incident;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.FetchType;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.PrePersist;
import jakarta.persistence.PreUpdate;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "incidents")
public class Incident {
    @Id @GeneratedValue(strategy = GenerationType.UUID) private UUID id;
    @Column(name = "reporter_id", nullable = false) private UUID reporterId;
    @ManyToOne(fetch = FetchType.EAGER) @JoinColumn(name = "emergency_type_id", nullable = false) private EmergencyType emergencyType;
    @Column(nullable = false) private String source;
    @Enumerated(EnumType.STRING) @Column(nullable = false) private IncidentStatus status;
    @Column(nullable = false) private String priority;
    @Column(nullable = false) private double latitude;
    @Column(nullable = false) private double longitude;
    private String notes;
    @Column(name = "triage_tag", length = 16) private String triageTag;
    @Column(name = "triage_notes", length = 500) private String triageNotes;
    @Column(name = "triage_updated_by") private UUID triageUpdatedBy;
    @Column(name = "triage_updated_at") private Instant triageUpdatedAt;
    @Column(name = "assigned_hospital_id") private UUID assignedHospitalId;
    @Column(name = "assigned_ambulance_id") private UUID assignedAmbulanceId;
    @Column(name = "assigned_doctor_id") private UUID assignedDoctorId;
    @Column(name = "eta_to_scene_minutes") private Integer etaToSceneMinutes;
    @Column(name = "eta_to_hospital_minutes") private Integer etaToHospitalMinutes;
    @Column(name = "created_at", nullable = false) private Instant createdAt;
    @Column(name = "updated_at", nullable = false) private Instant updatedAt;
    protected Incident() { }
    public Incident(UUID reporterId, EmergencyType emergencyType, double latitude, double longitude, String notes, String priority) {
        this.reporterId = reporterId; this.emergencyType = emergencyType; this.latitude = latitude; this.longitude = longitude;
        this.notes = notes; this.priority = priority; this.source = "MANUAL"; this.status = IncidentStatus.NEW;
    }
    @PrePersist void created() { createdAt = Instant.now(); updatedAt = createdAt; }
    @PreUpdate void updated() { updatedAt = Instant.now(); }
    public UUID getId() { return id; }
    public void setId(UUID id) { this.id = id; }
    public UUID getReporterId() { return reporterId; }
    public EmergencyType getEmergencyType() { return emergencyType; }
    public String getSource() { return source; }
    public IncidentStatus getStatus() { return status; }
    public String getPriority() { return priority; }
    public double getLatitude() { return latitude; }
    public double getLongitude() { return longitude; }
    public String getNotes() { return notes; }
    public String getTriageTag() { return triageTag; }
    public String getTriageNotes() { return triageNotes; }
    public UUID getTriageUpdatedBy() { return triageUpdatedBy; }
    public Instant getTriageUpdatedAt() { return triageUpdatedAt; }
    public UUID getAssignedHospitalId() { return assignedHospitalId; }
    public void setAssignedHospitalId(UUID assignedHospitalId) { this.assignedHospitalId = assignedHospitalId; }
    public UUID getAssignedAmbulanceId() { return assignedAmbulanceId; }
    public void setAssignedAmbulanceId(UUID assignedAmbulanceId) { this.assignedAmbulanceId = assignedAmbulanceId; }
    public UUID getAssignedDoctorId() { return assignedDoctorId; }
    public void setAssignedDoctorId(UUID assignedDoctorId) { this.assignedDoctorId = assignedDoctorId; }
    public Integer getEtaToSceneMinutes() { return etaToSceneMinutes; }
    public void setEtaToSceneMinutes(Integer etaToSceneMinutes) { this.etaToSceneMinutes = etaToSceneMinutes; }
    public Integer getEtaToHospitalMinutes() { return etaToHospitalMinutes; }
    public void setEtaToHospitalMinutes(Integer etaToHospitalMinutes) { this.etaToHospitalMinutes = etaToHospitalMinutes; }
    public Instant getCreatedAt() { return createdAt; }
    public void moveTo(IncidentStatus status) { this.status = status; }
    public void updateTriage(String tag, String notes, UUID actorId) {
        this.triageTag = tag;
        this.triageNotes = notes;
        this.triageUpdatedBy = actorId;
        this.triageUpdatedAt = Instant.now();
    }
}
