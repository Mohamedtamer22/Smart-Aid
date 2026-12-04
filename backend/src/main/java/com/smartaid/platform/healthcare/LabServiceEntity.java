package com.smartaid.platform.healthcare;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.math.BigDecimal;
import java.util.UUID;

@Entity
@Table(name = "lab_services")
public class LabServiceEntity {
    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    @Column(name = "laboratory_id", nullable = false)
    private UUID laboratoryId;

    @Column(name = "service_name", nullable = false, length = 160)
    private String serviceName;

    @Column(length = 64)
    private String category;

    @Column(name = "turnaround_hours")
    private Integer turnaroundHours = 24;

    @Column(nullable = false, precision = 10, scale = 2)
    private BigDecimal price = BigDecimal.ZERO;

    @Column(name = "preparation_instructions", length = 1000)
    private String preparationInstructions;

    @Column(nullable = false)
    private boolean available = true;

    @Column(name = "home_collection_supported", nullable = false)
    private boolean homeCollectionSupported = false;

    @Column(name = "sample_type", length = 64)
    private String sampleType;

    public LabServiceEntity() { }

    public LabServiceEntity(UUID laboratoryId, String serviceName, String category, Integer turnaroundHours, BigDecimal price) {
        this.laboratoryId = laboratoryId;
        this.serviceName = serviceName;
        this.category = category;
        this.turnaroundHours = turnaroundHours != null ? turnaroundHours : 24;
        this.price = price != null ? price : BigDecimal.ZERO;
    }

    public UUID getId() { return id; }
    public UUID getLaboratoryId() { return laboratoryId; }
    public String getServiceName() { return serviceName; }
    public void setServiceName(String serviceName) { this.serviceName = serviceName; }
    public String getCategory() { return category; }
    public void setCategory(String category) { this.category = category; }
    public Integer getTurnaroundHours() { return turnaroundHours; }
    public void setTurnaroundHours(Integer turnaroundHours) { this.turnaroundHours = turnaroundHours; }
    public BigDecimal getPrice() { return price; }
    public void setPrice(BigDecimal price) { this.price = price; }
    public String getPreparationInstructions() { return preparationInstructions; }
    public void setPreparationInstructions(String preparationInstructions) { this.preparationInstructions = preparationInstructions; }
    public boolean isAvailable() { return available; }
    public void setAvailable(boolean available) { this.available = available; }
    public boolean isHomeCollectionSupported() { return homeCollectionSupported; }
    public void setHomeCollectionSupported(boolean homeCollectionSupported) { this.homeCollectionSupported = homeCollectionSupported; }
    public String getSampleType() { return sampleType; }
    public void setSampleType(String sampleType) { this.sampleType = sampleType; }
}
