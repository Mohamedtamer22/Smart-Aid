package com.smartaid.platform.healthcare;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "pharmacies")
public class Pharmacy {
    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    @Column(nullable = false, length = 160)
    private String name;

    @Column(nullable = false)
    private String address;

    @Column(nullable = false)
    private double latitude;

    @Column(nullable = false)
    private double longitude;

    @Column(length = 32)
    private String phone;

    @Column(name = "opening_hours", nullable = false, length = 120)
    private String openingHours;

    @Column(nullable = false)
    private boolean verified;

    @Column(name = "emergency_supplies_available", nullable = false)
    private boolean emergencySuppliesAvailable;

    @Column(name = "owner_user_id")
    private UUID ownerUserId;

    @Column(name = "verification_status", nullable = false, length = 24)
    private String verificationStatus = "VERIFIED";

    @Column(name = "verified_by")
    private UUID verifiedBy;

    @Column(name = "verified_at")
    private Instant verifiedAt;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt = Instant.now();

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt = Instant.now();

    public Pharmacy() { }

    public Pharmacy(String name, String address, double latitude, double longitude, String phone, String openingHours, boolean verified, boolean emergencySuppliesAvailable) {
        this.name = name;
        this.address = address;
        this.latitude = latitude;
        this.longitude = longitude;
        this.phone = phone;
        this.openingHours = openingHours != null ? openingHours : "24/7";
        this.verified = verified;
        this.emergencySuppliesAvailable = emergencySuppliesAvailable;
        this.createdAt = Instant.now();
        this.updatedAt = Instant.now();
    }

    public UUID getId() { return id; }
    public String getName() { return name; }
    public String getAddress() { return address; }
    public double getLatitude() { return latitude; }
    public double getLongitude() { return longitude; }
    public String getPhone() { return phone; }
    public String getOpeningHours() { return openingHours; }
    public boolean isVerified() { return verified; }
    public void setVerified(boolean verified) { this.verified = verified; this.updatedAt = Instant.now(); }
    public boolean isEmergencySuppliesAvailable() { return emergencySuppliesAvailable; }
    public UUID getOwnerUserId() { return ownerUserId; }
    public void setOwnerUserId(UUID ownerUserId) { this.ownerUserId = ownerUserId; }
    public String getVerificationStatus() { return verificationStatus; }
    public void setVerificationStatus(String verificationStatus) { this.verificationStatus = verificationStatus; this.updatedAt = Instant.now(); }
    public UUID getVerifiedBy() { return verifiedBy; }
    public void setVerifiedBy(UUID verifiedBy) { this.verifiedBy = verifiedBy; }
    public Instant getVerifiedAt() { return verifiedAt; }
    public void setVerifiedAt(Instant verifiedAt) { this.verifiedAt = verifiedAt; }
    public Instant getCreatedAt() { return createdAt; }
    public Instant getUpdatedAt() { return updatedAt; }
}
