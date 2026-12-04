package com.smartaid.platform.healthcare;

import jakarta.validation.Valid;
import java.util.List;
import java.util.UUID;
import org.springframework.core.io.Resource;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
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
import org.springframework.web.multipart.MultipartFile;

@RestController
@RequestMapping("/api")
public class LaboratoryController {
    private final LaboratoryService laboratoryService;

    public LaboratoryController(LaboratoryService laboratoryService) {
        this.laboratoryService = laboratoryService;
    }

    @GetMapping("/laboratories")
    @PreAuthorize("isAuthenticated()")
    public List<HealthcareDtos.LaboratoryResponse> listLaboratories() {
        return laboratoryService.listLaboratories();
    }

    @PostMapping("/laboratories")
    @PreAuthorize("hasAnyRole('LAB_STAFF', 'ADMIN')")
    public ResponseEntity<HealthcareDtos.LaboratoryResponse> createLaboratory(
            Authentication auth,
            @Valid @RequestBody HealthcareDtos.CreateLaboratoryRequest request
    ) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(laboratoryService.createLaboratory(auth, request));
    }

    @GetMapping("/laboratories/{labId}/services")
    @PreAuthorize("isAuthenticated()")
    public List<HealthcareDtos.LabServiceResponse> listServices(@PathVariable UUID labId) {
        return laboratoryService.listLabServices(labId);
    }

    @PostMapping("/laboratories/{labId}/services")
    @PreAuthorize("hasAnyRole('LAB_STAFF', 'ADMIN')")
    public ResponseEntity<HealthcareDtos.LabServiceResponse> createService(
            Authentication auth,
            @PathVariable UUID labId,
            @Valid @RequestBody HealthcareDtos.CreateLabServiceRequest request
    ) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(laboratoryService.createLabService(auth, labId, request));
    }

    @PatchMapping("/laboratories/{labId}/services/{serviceId}")
    @PreAuthorize("hasAnyRole('LAB_STAFF', 'ADMIN')")
    public HealthcareDtos.LabServiceResponse updateService(
            Authentication auth,
            @PathVariable UUID labId,
            @PathVariable UUID serviceId,
            @Valid @RequestBody HealthcareDtos.UpdateLabServiceRequest request
    ) {
        return laboratoryService.updateLabService(auth, labId, serviceId, request);
    }

    @PostMapping("/lab-appointments")
    @PreAuthorize("isAuthenticated()")
    public ResponseEntity<HealthcareDtos.LabAppointmentResponse> bookAppointment(
            Authentication auth,
            @Valid @RequestBody HealthcareDtos.CreateLabAppointmentRequest request
    ) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(laboratoryService.bookLabAppointment(AuthContextHelper.userId(auth), request));
    }

    @GetMapping("/lab-appointments")
    @PreAuthorize("hasAnyRole('LAB_STAFF', 'DOCTOR', 'ADMIN')")
    public List<HealthcareDtos.LabAppointmentResponse> allAppointments(Authentication auth) {
        return laboratoryService.allLabAppointments(auth);
    }

    @GetMapping("/lab-appointments/mine")
    @PreAuthorize("isAuthenticated()")
    public List<HealthcareDtos.LabAppointmentResponse> myAppointments(Authentication auth) {
        return laboratoryService.myLabAppointments(AuthContextHelper.userId(auth));
    }

    @GetMapping("/lab-appointments/{appId}")
    @PreAuthorize("isAuthenticated()")
    public HealthcareDtos.LabAppointmentResponse getAppointment(Authentication auth, @PathVariable UUID appId) {
        return laboratoryService.getLabAppointment(auth, appId);
    }

    @PatchMapping("/lab-appointments/{appId}/status")
    @PreAuthorize("hasAnyRole('LAB_STAFF', 'ADMIN')")
    public HealthcareDtos.LabAppointmentResponse updateStatus(
            Authentication auth,
            @PathVariable UUID appId,
            @Valid @RequestBody HealthcareDtos.UpdateStatusRequest request
    ) {
        return laboratoryService.updateLabAppointmentStatus(auth, appId, request.status());
    }

    @PutMapping("/lab-appointments/{appId}/result")
    @PreAuthorize("hasAnyRole('LAB_STAFF', 'DOCTOR', 'ADMIN')")
    public HealthcareDtos.LabAppointmentResponse submitResult(
            Authentication auth,
            @PathVariable UUID appId,
            @Valid @RequestBody HealthcareDtos.SubmitLabResultRequest request
    ) {
        return laboratoryService.submitLabResult(auth, appId, request);
    }

    @PostMapping(value = "/lab-appointments/{appId}/result-file", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @PreAuthorize("hasAnyRole('LAB_STAFF', 'DOCTOR', 'ADMIN')")
    public HealthcareDtos.LabAppointmentResponse uploadResultFile(
            Authentication auth,
            @PathVariable UUID appId,
            @RequestParam("file") MultipartFile file
    ) {
        return laboratoryService.uploadLabResultFile(auth, appId, file);
    }

    @GetMapping("/lab-appointments/{appId}/result-file")
    @PreAuthorize("isAuthenticated()")
    public ResponseEntity<Resource> downloadResultFile(Authentication auth, @PathVariable UUID appId) {
        LaboratoryService.LoadedResultFile loaded = laboratoryService.downloadLabResultFile(auth, appId);
        return ResponseEntity.ok()
                .contentType(loaded.mediaType())
                .header(HttpHeaders.CONTENT_DISPOSITION,
                        ContentDisposition.attachment().filename(loaded.downloadFilename()).build().toString())
                .header("X-Content-Type-Options", "nosniff")
                .header(HttpHeaders.CACHE_CONTROL, "no-store")
                .body(loaded.resource());
    }

    @GetMapping("/lab-appointments/{appId}/report")
    @PreAuthorize("isAuthenticated()")
    public HealthcareDtos.LabReportResponse getReport(Authentication auth, @PathVariable UUID appId) {
        return laboratoryService.getLabReport(auth, appId);
    }
}
