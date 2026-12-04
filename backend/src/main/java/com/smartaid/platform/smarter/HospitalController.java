package com.smartaid.platform.smarter;

import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.exception.ApiException;
import jakarta.validation.Valid;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpStatus;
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
@RequestMapping("/api/hospitals")
public class HospitalController {
    private final HospitalRepository hospitals;
    private final HospitalService hospitalService;
    private final SmartErController smartErController;
    private final AuditService audit;

    public HospitalController(
            HospitalRepository hospitals,
            HospitalService hospitalService,
            SmartErController smartErController,
            AuditService audit
    ) {
        this.hospitals = hospitals;
        this.hospitalService = hospitalService;
        this.smartErController = smartErController;
        this.audit = audit;
    }

    @GetMapping
    @PreAuthorize("isAuthenticated()")
    List<HospitalDtos.HospitalResponse> verifiedHospitals() {
        return hospitalService.listVerifiedHospitals();
    }

    @GetMapping("/me/cases")
    @PreAuthorize("hasRole('HOSPITAL')")
    HospitalDtos.HospitalCasesResponse myCases(Authentication authentication) {
        return hospitalService.getMyCases(authentication);
    }

    @PostMapping("/me/cases/{incidentId}/acknowledge")
    @PreAuthorize("hasAnyRole('HOSPITAL','ADMIN')")
    HospitalDtos.HospitalCaseItem acknowledgeCase(
            Authentication authentication,
            @PathVariable UUID incidentId,
            @Valid @RequestBody HospitalDtos.HospitalCaseAckRequest request
    ) {
        return hospitalService.acknowledgeCase(authentication, incidentId, request);
    }

    @GetMapping("/{id}")
    @PreAuthorize("isAuthenticated()")
    HospitalDtos.HospitalResponse getHospital(@PathVariable UUID id) {
        return hospitalService.getHospital(id);
    }

    /** Compatibility alias for GET /api/hospitals/recommendation/{incidentId} */
    @GetMapping("/recommendation/{incidentId}")
    @PreAuthorize("hasAnyRole('EMS','ADMIN')")
    List<SmartErService.HospitalRecommendation> recommendation(@PathVariable UUID incidentId) {
        return smartErController.recommendations(incidentId);
    }

    /** Authorized hospital staff, EMS, or Admin can update operational congestion and refresh data freshness timestamp. */
    @PatchMapping("/{hospitalId}/capacity")
    @PreAuthorize("hasAnyRole('HOSPITAL', 'EMS', 'ADMIN')")
    HospitalDtos.HospitalCapacityResponse updateCapacity(
            Authentication authentication,
            @PathVariable UUID hospitalId,
            @Valid @RequestBody HospitalDtos.UpdateCapacityRequest request
    ) {
        HospitalDtos.HospitalCapacityResponse delegated = hospitalService.updateCapacity(authentication, hospitalId, request);
        if (delegated != null) {
            return delegated;
        }
        Hospital hospital = hospitals.findById(hospitalId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "HOSPITAL_NOT_FOUND", "Hospital was not found"));
        hospital.setEstimatedCongestion(request.estimatedCongestion());
        hospital.setUpdatedAt(Instant.now());
        Hospital saved = hospitals.save(hospital);
        if (audit != null && authentication != null && authentication.getPrincipal() instanceof UUID actorId) {
            audit.record(actorId, "HOSPITAL_CAPACITY_UPDATED", "HOSPITAL", saved.getId());
        }
        return new HospitalDtos.HospitalCapacityResponse(
                saved.getId().toString(),
                saved.getName(),
                saved.getEstimatedCongestion(),
                saved.getUpdatedAt(),
                request.sourceNote() != null ? request.sourceNote() : "Hospital Staff Manual Update"
        );
    }

    @PatchMapping("/{hospitalId}/capabilities")
    @PreAuthorize("hasAnyRole('HOSPITAL', 'EMS', 'ADMIN')")
    HospitalDtos.HospitalResponse updateCapabilities(
            Authentication authentication,
            @PathVariable UUID hospitalId,
            @Valid @RequestBody HospitalDtos.UpdateCapabilitiesRequest request
    ) {
        return hospitalService.updateCapabilities(authentication, hospitalId, request);
    }
}
