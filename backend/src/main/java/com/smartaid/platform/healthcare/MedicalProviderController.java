package com.smartaid.platform.healthcare;

import jakarta.validation.Valid;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api")
public class MedicalProviderController {
    private final MedicalProviderService providerService;

    public MedicalProviderController(MedicalProviderService providerService) {
        this.providerService = providerService;
    }

    @GetMapping("/medical-providers")
    @PreAuthorize("isAuthenticated()")
    public List<HealthcareDtos.MedicalProviderResponse> listProviders(@RequestParam(required = false) String type) {
        return providerService.listMedicalProviders(type);
    }

    @GetMapping("/medical-providers/me")
    @PreAuthorize("hasRole('DOCTOR')")
    public HealthcareDtos.MedicalProviderResponse myProviderProfile(Authentication auth) {
        return providerService.getMyProviderProfile(AuthContextHelper.userId(auth));
    }

    @PutMapping("/medical-providers/me/duty")
    @PreAuthorize("hasRole('DOCTOR')")
    public HealthcareDtos.MedicalProviderResponse updateMyDuty(
            Authentication auth,
            @Valid @RequestBody HealthcareDtos.DoctorDutyRequest request
    ) {
        return providerService.updateMyDuty(AuthContextHelper.userId(auth), request);
    }

    @GetMapping("/doctors/me/cases")
    @PreAuthorize("hasRole('DOCTOR')")
    public HealthcareDtos.DoctorCasesResponse myDoctorCases(Authentication auth) {
        return providerService.getMyCases(AuthContextHelper.userId(auth));
    }

    @GetMapping("/medical-providers/{providerId}")
    @PreAuthorize("isAuthenticated()")
    public HealthcareDtos.MedicalProviderResponse getProvider(@PathVariable UUID providerId) {
        return providerService.getMedicalProvider(providerId);
    }

    @PostMapping("/medical-providers")
    @PreAuthorize("hasAnyRole('DOCTOR', 'ADMIN')")
    public ResponseEntity<HealthcareDtos.MedicalProviderResponse> createProvider(
            Authentication auth,
            @Valid @RequestBody HealthcareDtos.CreateMedicalProviderRequest request
    ) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(providerService.createMedicalProvider(auth, request));
    }

    @PostMapping("/provider-appointments")
    @PreAuthorize("isAuthenticated()")
    public ResponseEntity<HealthcareDtos.ProviderAppointmentResponse> bookAppointment(
            Authentication auth,
            @Valid @RequestBody HealthcareDtos.CreateProviderAppointmentRequest request
    ) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(providerService.bookProviderAppointment(AuthContextHelper.userId(auth), request));
    }

    @GetMapping("/provider-appointments")
    @PreAuthorize("hasAnyRole('DOCTOR', 'ADMIN')")
    public List<HealthcareDtos.ProviderAppointmentResponse> allAppointments(Authentication auth) {
        return providerService.allProviderAppointments(auth);
    }

    @GetMapping("/provider-appointments/mine")
    @PreAuthorize("isAuthenticated()")
    public List<HealthcareDtos.ProviderAppointmentResponse> myAppointments(Authentication auth) {
        return providerService.myProviderAppointments(AuthContextHelper.userId(auth));
    }

    @GetMapping("/provider-appointments/{appId}")
    @PreAuthorize("isAuthenticated()")
    public HealthcareDtos.ProviderAppointmentResponse getAppointment(Authentication auth, @PathVariable UUID appId) {
        return providerService.getProviderAppointment(auth, appId);
    }

    @PatchMapping("/provider-appointments/{appId}/status")
    @PreAuthorize("hasAnyRole('DOCTOR', 'ADMIN')")
    public HealthcareDtos.ProviderAppointmentResponse updateStatus(
            Authentication auth,
            @PathVariable UUID appId,
            @Valid @RequestBody HealthcareDtos.UpdateStatusRequest request
    ) {
        return providerService.updateProviderAppointmentStatus(auth, appId, request.status(), true);
    }

    @PostMapping("/provider-appointments/{appId}/cancel")
    @PreAuthorize("isAuthenticated()")
    public HealthcareDtos.ProviderAppointmentResponse cancelAppointment(Authentication auth, @PathVariable UUID appId) {
        return providerService.updateProviderAppointmentStatus(auth, appId, "CANCELLED", false);
    }
}
