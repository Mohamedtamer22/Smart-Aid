package com.smartaid.platform.disaster;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.PrePersist;
import jakarta.persistence.PreUpdate;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "disaster_mode_state")
public class DisasterModeState {
    @Id
    private Short id = 1;

    @Column(nullable = false)
    private boolean active = false;

    @Column(name = "disaster_type", nullable = false, length = 64)
    private String disasterType = "NONE";

    @Column(name = "disaster_level", nullable = false, length = 32)
    private String disasterLevel = "NORMAL";

    @Column(name = "affected_area", nullable = false, length = 255)
    private String affectedArea = "N/A";

    @Column(name = "center_lat")
    private Double centerLat;

    @Column(name = "center_lng")
    private Double centerLng;

    @Column(name = "radius_km")
    private Double radiusKm;

    @Column(length = 1000)
    private String notes;

    @Column(name = "activated_by")
    private UUID activatedBy;

    @Column(name = "activated_at")
    private Instant activatedAt;

    @Column(name = "deactivated_at")
    private Instant deactivatedAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt = Instant.now();

    public DisasterModeState() { }

    @PrePersist
    @PreUpdate
    void touch() {
        this.updatedAt = Instant.now();
    }

    public void activate(
            UUID actorId,
            String disasterType,
            String disasterLevel,
            String affectedArea,
            Double centerLat,
            Double centerLng,
            Double radiusKm,
            String notes
    ) {
        this.id = 1;
        this.active = true;
        this.disasterType = disasterType;
        this.disasterLevel = disasterLevel;
        this.affectedArea = affectedArea;
        this.centerLat = centerLat;
        this.centerLng = centerLng;
        this.radiusKm = radiusKm;
        this.notes = notes;
        this.activatedBy = actorId;
        this.activatedAt = Instant.now();
        this.deactivatedAt = null;
        this.updatedAt = this.activatedAt;
    }

    public void deactivate() {
        this.id = 1;
        this.active = false;
        this.deactivatedAt = Instant.now();
        this.updatedAt = this.deactivatedAt;
    }

    public Short getId() { return id; }
    public boolean isActive() { return active; }
    public String getDisasterType() { return disasterType; }
    public String getDisasterLevel() { return disasterLevel; }
    public String getAffectedArea() { return affectedArea; }
    public Double getCenterLat() { return centerLat; }
    public Double getCenterLng() { return centerLng; }
    public Double getRadiusKm() { return radiusKm; }
    public String getNotes() { return notes; }
    public UUID getActivatedBy() { return activatedBy; }
    public Instant getActivatedAt() { return activatedAt; }
    public Instant getDeactivatedAt() { return deactivatedAt; }
    public Instant getUpdatedAt() { return updatedAt; }
}
