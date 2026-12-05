package com.smartaid.platform.security;

import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.not;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.authentication;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.smartaid.platform.admin.AdminController;
import com.smartaid.platform.admin.AdminService;
import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.exception.ApiException;
import com.smartaid.platform.exception.GlobalExceptionHandler;
import com.smartaid.platform.healthcare.BloodBankController;
import com.smartaid.platform.healthcare.BloodBankService;
import com.smartaid.platform.healthcare.LaboratoryController;
import com.smartaid.platform.healthcare.LaboratoryService;
import com.smartaid.platform.healthcare.MedicalDeliveryController;
import com.smartaid.platform.healthcare.MedicalDeliveryService;
import com.smartaid.platform.healthcare.MedicalHandoverController;
import com.smartaid.platform.healthcare.MedicalHandoverService;
import com.smartaid.platform.healthcare.MedicalProviderController;
import com.smartaid.platform.healthcare.MedicalProviderService;
import com.smartaid.platform.healthcare.PharmacyController;
import com.smartaid.platform.healthcare.PharmacyService;
import com.smartaid.platform.smarter.HospitalController;
import com.smartaid.platform.smarter.HospitalRepository;
import com.smartaid.platform.smarter.HospitalService;
import com.smartaid.platform.smarter.SmartErController;
import com.smartaid.platform.websocket.WebSocketConfig;
import java.util.Arrays;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.context.annotation.ComponentScan;
import org.springframework.context.annotation.FilterType;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

@WebMvcTest(
    controllers = {
        HospitalController.class,
        BloodBankController.class,
        PharmacyController.class,
        LaboratoryController.class,
        MedicalProviderController.class,
        MedicalDeliveryController.class,
        MedicalHandoverController.class,
        AdminController.class
    },
    excludeFilters = @ComponentScan.Filter(type = FilterType.ASSIGNABLE_TYPE, classes = WebSocketConfig.class)
)
@Import({
    SecurityConfig.class,
    JwtService.class,
    JwtAuthenticationFilter.class,
    SecurityErrorWriter.class,
    GlobalExceptionHandler.class
})
@TestPropertySource(properties = {
    "smartaid.security.jwt-secret=SmartAidTestSecretKeyMustBeAtLeast32BytesLong!",
    "smartaid.security.access-token-minutes=60",
    "smartaid.security.refresh-token-days=14",
    "smartaid.security.cors-allowed-origins=http://localhost:*"
})
class CrossOrgOwnershipSecurityWebMvcTest {
    @Autowired
    private MockMvc mockMvc;

    @MockitoBean private HospitalRepository hospitalRepository;
    @MockitoBean private HospitalService hospitalService;
    @MockitoBean private SmartErController smartErController;
    @MockitoBean private AuditService auditService;
    @MockitoBean private BloodBankService bloodBankService;
    @MockitoBean private PharmacyService pharmacyService;
    @MockitoBean private LaboratoryService laboratoryService;
    @MockitoBean private MedicalProviderService medicalProviderService;
    @MockitoBean private MedicalDeliveryService medicalDeliveryService;
    @MockitoBean private MedicalHandoverService medicalHandoverService;
    @MockitoBean private AdminService adminService;
    @MockitoBean private UserAccountRepository userAccountRepository;

    private Authentication auth(String... roles) {
        return new UsernamePasswordAuthenticationToken(
                UUID.randomUUID(),
                null,
                Arrays.stream(roles).map(r -> new SimpleGrantedAuthority("ROLE_" + r)).toList()
        );
    }

    @Test
    void phase7AndPortalEndpoints_rejectUnauthenticated_andEnforceStrictCsp() throws Exception {
        for (String path : List.of(
                "/api/hospitals/me/cases",
                "/api/blood-donors/me",
                "/api/blood-donation-offers/mine",
                "/api/medicine-donations/mine",
                "/api/medicine-assistance-requests/mine",
                "/api/medical-providers/me",
                "/api/doctors/me/cases",
                "/api/admin/organizations/pending"
        )) {
            mockMvc.perform(get(path))
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"))
                    .andExpect(header().string("Content-Security-Policy", not(containsString("'unsafe-inline'"))));
        }

        // Swagger UI has its own permissive CSP chain
        mockMvc.perform(get("/swagger-ui.html"))
                .andExpect(header().string("Content-Security-Policy", containsString("'unsafe-inline'")));
    }

    @Test
    void nonAdminRoles_areBlockedFromOrganizationVerificationQueue() throws Exception {
        UUID orgId = UUID.randomUUID();
        for (String role : List.of("USER", "VOLUNTEER", "EMS", "HOSPITAL", "PHARMACIST", "LAB_STAFF", "BLOOD_BANK_STAFF", "DOCTOR")) {
            mockMvc.perform(get("/api/admin/organizations/pending")
                            .with(authentication(auth("USER", role))))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.code").value("ACCESS_DENIED"));

            mockMvc.perform(post("/api/admin/organizations/PHARMACY/{id}/verify", orgId)
                            .with(authentication(auth("USER", role)))
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"approved\":true}"))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.code").value("ACCESS_DENIED"));
        }
    }

    @Test
    void crossRoleAndCrossOrgOwnershipRejections_returnStructured403Responses() throws Exception {
        UUID otherOrgId = UUID.randomUUID();
        UUID medId = UUID.randomUUID();
        UUID orderId = UUID.randomUUID();
        UUID donationId = UUID.randomUUID();
        UUID assistId = UUID.randomUUID();
        UUID bloodReqId = UUID.randomUUID();
        UUID labSvcId = UUID.randomUUID();
        UUID labAppId = UUID.randomUUID();
        UUID provAppId = UUID.randomUUID();

        // Role gating on doctor / hospital / pharmacy / blood-bank / lab portal routes
        mockMvc.perform(get("/api/hospitals/me/cases").with(authentication(auth("USER"))))
                .andExpect(status().isForbidden());
        mockMvc.perform(get("/api/medical-providers/me").with(authentication(auth("LAB_STAFF"))))
                .andExpect(status().isForbidden());
        mockMvc.perform(put("/api/medical-providers/me/duty")
                        .with(authentication(auth("USER")))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"onDuty\":true}"))
                .andExpect(status().isForbidden());
        mockMvc.perform(get("/api/pharmacies/{id}/orders", otherOrgId).with(authentication(auth("DOCTOR"))))
                .andExpect(status().isForbidden());
        mockMvc.perform(post("/api/pharmacies/orders/{id}/verify-prescription", orderId)
                        .with(authentication(auth("USER")))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"approved\":true}"))
                .andExpect(status().isForbidden());
        mockMvc.perform(patch("/api/medicine-donations/{id}/review", donationId)
                        .with(authentication(auth("USER")))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"status\":\"APPROVED_STOCKED\"}"))
                .andExpect(status().isForbidden());
        mockMvc.perform(patch("/api/medicine-assistance-requests/{id}/allocate", assistId)
                        .with(authentication(auth("USER")))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"status\":\"ALLOCATED\"}"))
                .andExpect(status().isForbidden());
        mockMvc.perform(get("/api/blood-requests/{id}/matching-donors", bloodReqId)
                        .with(authentication(auth("PHARMACIST"))))
                .andExpect(status().isForbidden());
        mockMvc.perform(patch("/api/laboratories/{id}/services/{svcId}", otherOrgId, labSvcId)
                        .with(authentication(auth("PHARMACIST")))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"available\":false}"))
                .andExpect(status().isForbidden());

        // Cross-org ownership denials propagated cleanly by GlobalExceptionHandler
        when(hospitalService.updateCapacity(any(), eq(otherOrgId), any()))
                .thenThrow(new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED",
                        "You are only authorized to manage your own verified hospital facility"));
        mockMvc.perform(patch("/api/hospitals/{id}/capacity", otherOrgId)
                        .with(authentication(auth("HOSPITAL")))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"estimatedCongestion\":55}"))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("ACCESS_DENIED"));

        when(hospitalService.getMyCases(any()))
                .thenThrow(new ApiException(HttpStatus.FORBIDDEN, "HOSPITAL_NOT_VERIFIED",
                        "Hospital partner verification is pending or unlinked"));
        mockMvc.perform(get("/api/hospitals/me/cases")
                        .with(authentication(auth("HOSPITAL"))))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("HOSPITAL_NOT_VERIFIED"));

        when(pharmacyService.updatePharmacyInventory(any(), eq(otherOrgId), eq(medId), any()))
                .thenThrow(new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "You do not own or manage this pharmacy"));
        mockMvc.perform(put("/api/pharmacies/{id}/inventory/{medId}", otherOrgId, medId)
                        .with(authentication(auth("PHARMACIST")))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"stockQuantity\":10,\"unitPrice\":5.00}"))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("ACCESS_DENIED"));

        when(bloodBankService.updateBloodInventory(any(), eq(otherOrgId), eq("O-"), eq(10)))
                .thenThrow(new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "You do not own or manage this blood bank"));
        mockMvc.perform(put("/api/blood-banks/{id}/inventory/O-", otherOrgId)
                        .with(authentication(auth("BLOOD_BANK_STAFF")))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"unitsAvailable\":10}"))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("ACCESS_DENIED"));

        when(laboratoryService.downloadLabResultFile(any(), eq(labAppId)))
                .thenThrow(new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "You cannot access another patient's lab record"));
        mockMvc.perform(get("/api/lab-appointments/{id}/result-file", labAppId)
                        .with(authentication(auth("USER"))))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("ACCESS_DENIED"));

        when(medicalDeliveryService.trackDelivery(any(), eq("SA-DEL-OTHER")))
                .thenThrow(new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "You are not authorized to track this medical delivery"));
        mockMvc.perform(get("/api/medical-deliveries/track/SA-DEL-OTHER")
                        .with(authentication(auth("USER"))))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("ACCESS_DENIED"));

        when(medicalProviderService.updateProviderAppointmentStatus(any(), eq(provAppId), eq("CONFIRMED"), eq(true)))
                .thenThrow(new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "You do not own or manage this medical provider profile"));
        mockMvc.perform(patch("/api/provider-appointments/{id}/status", provAppId)
                        .with(authentication(auth("DOCTOR")))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"status\":\"CONFIRMED\"}"))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("ACCESS_DENIED"));
    }
}
