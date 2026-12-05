package com.smartaid.platform.healthcare;

import static org.hamcrest.Matchers.containsString;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.authentication;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.exception.GlobalExceptionHandler;
import com.smartaid.platform.security.JwtAuthenticationFilter;
import com.smartaid.platform.security.JwtService;
import com.smartaid.platform.security.SecurityConfig;
import com.smartaid.platform.security.SecurityErrorWriter;
import com.smartaid.platform.websocket.WebSocketConfig;
import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.context.annotation.ComponentScan;
import org.springframework.context.annotation.FilterType;
import org.springframework.context.annotation.Import;
import org.springframework.core.io.ByteArrayResource;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

@WebMvcTest(
    controllers = {
        BloodBankController.class,
        PharmacyController.class,
        LaboratoryController.class,
        MedicalProviderController.class,
        MedicalDeliveryController.class,
        MedicalHandoverController.class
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
class HealthcareWebMvcTest {
    @Autowired
    private MockMvc mockMvc;

    @MockitoBean private BloodBankService bloodBankService;
    @MockitoBean private PharmacyService pharmacyService;
    @MockitoBean private LaboratoryService laboratoryService;
    @MockitoBean private MedicalProviderService providerService;
    @MockitoBean private MedicalDeliveryService deliveryService;
    @MockitoBean private MedicalHandoverService handoverService;
    @MockitoBean private UserAccountRepository userAccountRepository;

    private Authentication auth(String... roles) {
        return new UsernamePasswordAuthenticationToken(
                UUID.randomUUID(),
                null,
                Arrays.stream(roles).map(r -> new SimpleGrantedAuthority("ROLE_" + r)).toList()
        );
    }

    @Test
    void swaggerEntryPath_is_permitted_with_swagger_compatible_csp() throws Exception {
        mockMvc.perform(get("/swagger-ui.html"))
                .andExpect(header().string("Content-Security-Policy", containsString("'unsafe-inline'")));
    }

    @Test
    void labResultFile_upload_and_download_preserve_rbac_and_nosniff_headers() throws Exception {
        UUID appId = UUID.randomUUID();
        UUID labId = UUID.randomUUID();
        UUID svcId = UUID.randomUUID();
        byte[] pdfBytes = "%PDF-1.4\n".getBytes(StandardCharsets.US_ASCII);
        MockMultipartFile file = new MockMultipartFile("file", "report.pdf", "application/pdf", pdfBytes);

        // Unauthenticated blocked
        mockMvc.perform(multipart("/api/lab-appointments/{appId}/result-file", appId).file(file))
                .andExpect(status().isUnauthorized());

        // Citizen cannot upload lab result file
        mockMvc.perform(multipart("/api/lab-appointments/{appId}/result-file", appId)
                        .file(file)
                        .with(authentication(auth("USER"))))
                .andExpect(status().isForbidden());

        when(laboratoryService.uploadLabResultFile(any(), eq(appId), any())).thenReturn(
                new HealthcareDtos.LabAppointmentResponse(
                        appId, UUID.randomUUID(), labId, svcId, Instant.now(), "COMPLETED",
                        "Summary", false, null, "/api/lab-appointments/" + appId + "/result-file",
                        Map.of("hb", 13.5), LaboratoryService.NON_DIAGNOSTIC_DISCLAIMER,
                        UUID.randomUUID(), Instant.now(), Instant.now(), Instant.now(),
                        "Cairo Lab", "CBC", "Demo Citizen"
                )
        );

        mockMvc.perform(multipart("/api/lab-appointments/{appId}/result-file", appId)
                        .file(file)
                        .with(authentication(auth("LAB_STAFF"))))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.resultFileUrl").value("/api/lab-appointments/" + appId + "/result-file"))
                .andExpect(jsonPath("$.labName").value("Cairo Lab"));

        when(laboratoryService.downloadLabResultFile(any(), eq(appId))).thenReturn(
                new LaboratoryService.LoadedResultFile(
                        new ByteArrayResource(pdfBytes),
                        MediaType.APPLICATION_PDF,
                        "lab-result-" + appId + ".pdf"
                )
        );

        mockMvc.perform(get("/api/lab-appointments/{appId}/result-file", appId)
                        .with(authentication(auth("USER"))))
                .andExpect(status().isOk())
                .andExpect(header().string(HttpHeaders.CONTENT_DISPOSITION, containsString("attachment")))
                .andExpect(header().string("X-Content-Type-Options", "nosniff"));
    }

    @Test
    void medicineDonations_and_doctorEndpoints_enforce_validation_and_rbac() throws Exception {
        // Citizen cannot access /api/doctors/me/cases
        mockMvc.perform(get("/api/doctors/me/cases").with(authentication(auth("USER"))))
                .andExpect(status().isForbidden());

        // Citizen cannot create medicine catalog item
        mockMvc.perform(post("/api/medicines")
                        .with(authentication(auth("USER")))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"name\":\"Ibuprofen\",\"isEmergencySupply\":false,\"prescriptionRequired\":false}"))
                .andExpect(status().isForbidden());

        when(pharmacyService.createMedicine(any(), any())).thenReturn(
                new HealthcareDtos.MedicineResponse(
                        UUID.randomUUID(), "Ibuprofen", "Ibuprofen", "Tablet", "400mg", "ANALGESIC",
                        "CairoPharma", false, false, Instant.now()
                )
        );
        mockMvc.perform(post("/api/medicines")
                        .with(authentication(auth("PHARMACIST")))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"name\":\"Ibuprofen\",\"isEmergencySupply\":false,\"prescriptionRequired\":false}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.name").value("Ibuprofen"))
                .andExpect(jsonPath("$.emergencySupply").value(false));

        // Medicine donation with unsealed packaging -> 400 VALIDATION_ERROR
        mockMvc.perform(post("/api/medicine-donations")
                        .with(authentication(auth("USER")))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "pharmacyId":"%s",
                                  "medicineName":"Paracetamol",
                                  "quantity":2,
                                  "expiryDate":"2030-01-01",
                                  "sealedPackagingConfirmed":false,
                                  "isPrescriptionMedicine":false
                                }
                                """.formatted(UUID.randomUUID())))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"));
    }
}
