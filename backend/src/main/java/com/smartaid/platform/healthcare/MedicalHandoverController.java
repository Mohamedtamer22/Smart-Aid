package com.smartaid.platform.healthcare;

import jakarta.validation.Valid;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api")
public class MedicalHandoverController {
    private final MedicalHandoverService handoverService;

    public MedicalHandoverController(MedicalHandoverService handoverService) {
        this.handoverService = handoverService;
    }

    @PostMapping("/handovers")
    @PreAuthorize("hasAnyRole('EMS', 'ADMIN')")
    public ResponseEntity<HealthcareDtos.MedicalHandoverResponse> createHandover(
            Authentication auth,
            @Valid @RequestBody HealthcareDtos.CreateHandoverRequest request
    ) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(handoverService.createHandover(AuthContextHelper.userId(auth), request));
    }

    @GetMapping("/handovers/pending")
    @PreAuthorize("hasAnyRole('HOSPITAL', 'EMS', 'DOCTOR', 'ADMIN')")
    public List<HealthcareDtos.MedicalHandoverResponse> pendingHandovers(Authentication auth) {
        return handoverService.pendingHandovers(auth);
    }

    @GetMapping("/handovers/{handoverId}")
    @PreAuthorize("hasAnyRole('HOSPITAL', 'EMS', 'DOCTOR', 'ADMIN')")
    public HealthcareDtos.MedicalHandoverResponse getHandover(Authentication auth, @PathVariable UUID handoverId) {
        return handoverService.getHandover(auth, handoverId);
    }

    @GetMapping("/handovers/incident/{incidentId}")
    @PreAuthorize("hasAnyRole('HOSPITAL', 'EMS', 'DOCTOR', 'ADMIN')")
    public HealthcareDtos.MedicalHandoverResponse getByIncident(Authentication auth, @PathVariable UUID incidentId) {
        return handoverService.getHandoverByIncident(auth, incidentId);
    }

    @GetMapping("/incidents/{incidentId}/handover")
    @PreAuthorize("hasAnyRole('HOSPITAL', 'EMS', 'DOCTOR', 'ADMIN')")
    public HealthcareDtos.MedicalHandoverResponse getByIncidentAlias(Authentication auth, @PathVariable UUID incidentId) {
        return handoverService.getHandoverByIncident(auth, incidentId);
    }

    @PostMapping("/handovers/{handoverId}/acknowledge")
    @PreAuthorize("hasAnyRole('HOSPITAL', 'DOCTOR', 'ADMIN')")
    public HealthcareDtos.MedicalHandoverResponse acknowledge(
            Authentication auth,
            @PathVariable UUID handoverId,
            @Valid @RequestBody HealthcareDtos.AcknowledgeHandoverRequest request
    ) {
        return handoverService.acknowledgeHandover(auth, handoverId, request.receivingStaffName());
    }
}
