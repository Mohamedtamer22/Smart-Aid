package com.smartaid.platform.resource;

import com.smartaid.platform.exception.ApiException;
import jakarta.validation.Valid;
import java.time.Instant;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.UUID;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.lang.NonNull;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/ambulances")
public class AmbulanceController {
    private static final Set<String> VALID_AMBULANCE_STATUSES = Set.of(
            "AVAILABLE", "ASSIGNED", "EN_ROUTE", "ARRIVED", "TRANSPORTING", "AT_HOSPITAL", "COMPLETED"
    );

    private final AmbulanceRepository ambulances;
    private final AmbulanceTrackingRepository trackingRepo;

    public AmbulanceController(AmbulanceRepository ambulances) {
        this(ambulances, null);
    }

    @Autowired
    public AmbulanceController(AmbulanceRepository ambulances, AmbulanceTrackingRepository trackingRepo) {
        this.ambulances = ambulances;
        this.trackingRepo = trackingRepo;
    }

    @GetMapping
    @PreAuthorize("isAuthenticated()")
    public List<ResourceDtos.AmbulanceResponse> listAll() {
        return ambulances.findAll().stream().map(this::toResponse).toList();
    }

    @GetMapping("/available")
    @PreAuthorize("isAuthenticated()")
    public List<ResourceDtos.AmbulanceResponse> listAvailable() {
        return ambulances.findByStatus("AVAILABLE").stream().map(this::toResponse).toList();
    }

    @GetMapping("/{id}/tracking")
    @PreAuthorize("hasAnyRole('EMS', 'ADMIN', 'HOSPITAL')")
    public List<ResourceDtos.AmbulanceTrackingResponse> trackingHistory(@PathVariable @NonNull UUID id) {
        if (!ambulances.existsById(id)) {
            throw new ApiException(HttpStatus.NOT_FOUND, "AMBULANCE_NOT_FOUND", "Ambulance not found");
        }
        if (trackingRepo == null) {
            return List.of();
        }
        return trackingRepo.findTop50ByAmbulanceIdOrderByRecordedAtDesc(id).stream()
                .map(t -> new ResourceDtos.AmbulanceTrackingResponse(
                        t.getId(), t.getAmbulanceId(), t.getLatitude(), t.getLongitude(), t.getRecordedAt()))
                .toList();
    }

    @PostMapping
    @PreAuthorize("hasAnyRole('EMS', 'ADMIN')")
    @Transactional
    public ResponseEntity<ResourceDtos.AmbulanceResponse> create(@Valid @RequestBody ResourceDtos.CreateAmbulanceRequest request) {
        String normalizedStatus = request.status() != null && !request.status().isBlank()
                ? validateStatus(request.status())
                : "AVAILABLE";
        validateCoordinates(request.latitude(), request.longitude());
        Ambulance ambulance = new Ambulance(
                request.callSign().trim(),
                normalizedStatus,
                request.latitude(),
                request.longitude()
        );
        Ambulance saved = ambulances.save(ambulance);
        recordTrackingIfLocated(saved);
        return ResponseEntity.status(HttpStatus.CREATED).body(toResponse(saved));
    }

    @PatchMapping("/{id}/status")
    @PreAuthorize("hasAnyRole('EMS', 'ADMIN')")
    @Transactional
    public ResourceDtos.AmbulanceResponse updateStatus(
            @PathVariable @NonNull UUID id,
            @Valid @RequestBody ResourceDtos.UpdateAmbulanceStatusRequest request
    ) {
        Ambulance ambulance = ambulances.findById(id)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Ambulance not found"));
        String normalizedStatus = validateStatus(request.status());
        validateCoordinates(request.latitude(), request.longitude());
        ambulance.setStatus(normalizedStatus);
        if (request.latitude() != null) ambulance.setLatitude(request.latitude());
        if (request.longitude() != null) ambulance.setLongitude(request.longitude());
        ambulance.setUpdatedAt(Instant.now());
        Ambulance saved = ambulances.save(ambulance);
        recordTrackingIfLocated(saved);
        return toResponse(saved);
    }

    private void recordTrackingIfLocated(Ambulance saved) {
        if (trackingRepo != null && saved.getId() != null
                && saved.getLatitude() != null && saved.getLongitude() != null) {
            trackingRepo.save(new AmbulanceTracking(saved.getId(), saved.getLatitude(), saved.getLongitude()));
        }
    }

    private String validateStatus(String rawStatus) {
        String normalized = rawStatus == null ? "" : rawStatus.trim().toUpperCase(Locale.ROOT);
        if (!VALID_AMBULANCE_STATUSES.contains(normalized)) {
            throw new ApiException(
                    HttpStatus.BAD_REQUEST,
                    "INVALID_AMBULANCE_STATUS",
                    "Ambulance status must be one of " + VALID_AMBULANCE_STATUSES
            );
        }
        return normalized;
    }

    private void validateCoordinates(Double lat, Double lon) {
        if (lat != null && (!Double.isFinite(lat) || lat < -90.0 || lat > 90.0)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_COORDINATES", "latitude must be between -90 and 90");
        }
        if (lon != null && (!Double.isFinite(lon) || lon < -180.0 || lon > 180.0)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_COORDINATES", "longitude must be between -180 and 180");
        }
    }

    private ResourceDtos.AmbulanceResponse toResponse(Ambulance a) {
        return new ResourceDtos.AmbulanceResponse(
                a.getId(),
                a.getCallSign(),
                a.getStatus(),
                a.getLatitude(),
                a.getLongitude(),
                a.getUpdatedAt()
        );
    }
}
