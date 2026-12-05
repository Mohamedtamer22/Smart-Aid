package com.smartaid.platform.ems;

import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/ems")
public class EmsController {
    private final EmsService ems;

    public EmsController(EmsService ems) {
        this.ems = ems;
    }

    @GetMapping("/dashboard")
    @PreAuthorize("hasAnyRole('EMS','ADMIN')")
    EmsDtos.DashboardResponse dashboard() {
        return ems.dashboard();
    }

    @GetMapping("/incidents/{incidentId}")
    @PreAuthorize("hasAnyRole('EMS','ADMIN')")
    EmsDtos.IncidentDetail incident(@PathVariable UUID incidentId) {
        return ems.incident(incidentId);
    }

    @PostMapping("/incidents/{incidentId}/assign")
    @PreAuthorize("hasAnyRole('EMS','ADMIN')")
    EmsDtos.IncidentDetail assign(@PathVariable UUID incidentId, Authentication authentication) {
        return ems.assign((UUID) authentication.getPrincipal(), incidentId);
    }

    @PostMapping("/incidents/{incidentId}/assign-responders")
    @PreAuthorize("hasAnyRole('EMS','ADMIN')")
    EmsDtos.IncidentDetail assignResponders(
            @PathVariable UUID incidentId,
            @Valid @RequestBody EmsDtos.AssignRespondersRequest request,
            Authentication authentication
    ) {
        return ems.assignResponders((UUID) authentication.getPrincipal(), incidentId, request);
    }

    @PostMapping("/incidents/{incidentId}/assign-ambulance")
    @PreAuthorize("hasAnyRole('EMS','ADMIN')")
    EmsDtos.IncidentDetail assignAmbulance(
            @PathVariable UUID incidentId,
            @Valid @RequestBody EmsDtos.AssignAmbulanceRequest request,
            Authentication authentication
    ) {
        return ems.assignAmbulance((UUID) authentication.getPrincipal(), incidentId, request);
    }

    @PostMapping("/incidents/{incidentId}/select-hospital")
    @PreAuthorize("hasAnyRole('EMS','ADMIN')")
    EmsDtos.IncidentDetail selectHospital(
            @PathVariable UUID incidentId,
            @Valid @RequestBody EmsDtos.SelectHospitalRequest request,
            Authentication authentication
    ) {
        return ems.selectHospital((UUID) authentication.getPrincipal(), incidentId, request);
    }

    @PostMapping("/incidents/{incidentId}/assign-doctor")
    @PreAuthorize("hasAnyRole('EMS','ADMIN','HOSPITAL')")
    EmsDtos.IncidentDetail assignDoctor(
            @PathVariable UUID incidentId,
            @Valid @RequestBody EmsDtos.AssignDoctorRequest request,
            Authentication authentication
    ) {
        return ems.assignDoctor(authentication, incidentId, request);
    }
}
