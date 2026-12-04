package com.smartaid.platform.healthcare;

import jakarta.validation.Valid;
import java.util.List;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/medical-deliveries")
public class MedicalDeliveryController {
    private final MedicalDeliveryService deliveryService;

    public MedicalDeliveryController(MedicalDeliveryService deliveryService) {
        this.deliveryService = deliveryService;
    }

    @GetMapping
    @PreAuthorize("hasAnyRole('PHARMACIST', 'ADMIN')")
    public List<HealthcareDtos.MedicalDeliveryResponse> listDeliveries(Authentication auth) {
        return deliveryService.listDeliveries(auth);
    }

    @PostMapping
    @PreAuthorize("hasAnyRole('PHARMACIST', 'ADMIN')")
    public ResponseEntity<HealthcareDtos.MedicalDeliveryResponse> createDelivery(
            Authentication auth,
            @Valid @RequestBody HealthcareDtos.CreateDeliveryRequest request
    ) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(deliveryService.createDelivery(auth, request));
    }

    @GetMapping("/track/{trackingCode}")
    @PreAuthorize("isAuthenticated()")
    public HealthcareDtos.MedicalDeliveryResponse track(Authentication auth, @PathVariable String trackingCode) {
        return deliveryService.trackDelivery(auth, trackingCode);
    }

    @PatchMapping("/{trackingCode}/status")
    @PreAuthorize("hasAnyRole('PHARMACIST', 'ADMIN')")
    public HealthcareDtos.MedicalDeliveryResponse updateStatus(
            Authentication auth,
            @PathVariable String trackingCode,
            @Valid @RequestBody HealthcareDtos.UpdateStatusRequest request
    ) {
        return deliveryService.updateDeliveryStatus(auth, trackingCode, request.status(), null);
    }

    @PostMapping("/{trackingCode}/telemetry")
    @PreAuthorize("hasAnyRole('PHARMACIST', 'ADMIN')")
    public HealthcareDtos.MedicalDeliveryResponse updateTelemetry(
            Authentication auth,
            @PathVariable String trackingCode,
            @Valid @RequestBody HealthcareDtos.DeliveryTelemetryRequest request
    ) {
        return deliveryService.updateDeliveryStatus(auth, trackingCode, request.deliveryStatus(), request.etaMinutes());
    }
}
