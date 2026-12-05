package com.smartaid.platform.security;

import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.hasSize;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.verifyNoMoreInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.authentication;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

import com.smartaid.platform.admin.AdminController;
import com.smartaid.platform.admin.AdminService;
import com.smartaid.platform.analytics.AnalyticsController;
import com.smartaid.platform.analytics.AnalyticsService;
import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.common.SandboxAdapterStatus;
import com.smartaid.platform.disaster.DisasterController;
import com.smartaid.platform.disaster.DisasterService;
import com.smartaid.platform.ems.EmsController;
import com.smartaid.platform.ems.EmsDtos;
import com.smartaid.platform.ems.EmsService;
import com.smartaid.platform.exception.GlobalExceptionHandler;
import com.smartaid.platform.incident.IncidentController;
import com.smartaid.platform.incident.IncidentDtos;
import com.smartaid.platform.incident.IncidentService;
import com.smartaid.platform.map.MapController;
import com.smartaid.platform.map.MapDtos;
import com.smartaid.platform.map.MapService;
import com.smartaid.platform.smarter.HospitalController;
import com.smartaid.platform.smarter.HospitalDtos;
import com.smartaid.platform.smarter.HospitalRepository;
import com.smartaid.platform.smarter.HospitalService;
import com.smartaid.platform.smarter.SmartErController;
import com.smartaid.platform.volunteer.VolunteerDtos;
import com.smartaid.platform.volunteer.VolunteerService;
import com.smartaid.platform.websocket.WebSocketConfig;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Arrays;
import java.util.Date;
import java.util.List;
import java.util.UUID;
import javax.crypto.SecretKey;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.context.annotation.ComponentScan;
import org.springframework.context.annotation.FilterType;
import org.springframework.context.annotation.Import;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.http.MediaType;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

@WebMvcTest(
    controllers = {
        IncidentController.class,
        HospitalController.class,
        AdminController.class,
        EmsController.class,
        MapController.class,
        AnalyticsController.class,
        DisasterController.class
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
    "smartaid.security.cors-allowed-origins=http://localhost:*",
    "smartaid.dispatch.maximum-radius-km=15",
    "smartaid.smart-er.travel-time-weight=0.30",
    "smartaid.smart-er.capability-weight=0.30",
    "smartaid.smart-er.specialty-weight=0.25",
    "smartaid.smart-er.congestion-weight=0.15"
})
class SecurityRbacWebMvcTest {
    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private JwtService jwtService;

    @Value("${smartaid.security.jwt-secret}")
    private String jwtSecret;

    @MockitoBean private IncidentService incidentService;
    @MockitoBean private VolunteerService volunteerService;
    @MockitoBean private HospitalRepository hospitalRepository;
    @MockitoBean private HospitalService hospitalService;
    @MockitoBean private SmartErController smartErController;
    @MockitoBean private AuditService auditService;
    @MockitoBean private AdminService adminService;
    @MockitoBean private EmsService emsService;
    @MockitoBean private MapService mapService;
    @MockitoBean private AnalyticsService analyticsService;
    @MockitoBean private DisasterService disasterService;
    @MockitoBean private UserAccountRepository userAccountRepository;

    private Authentication auth(String... roles) {
        List<SimpleGrantedAuthority> authorities = Arrays.stream(roles)
            .map(r -> new SimpleGrantedAuthority("ROLE_" + r))
            .toList();
        return new UsernamePasswordAuthenticationToken(UUID.randomUUID(), null, authorities);
    }

    @Test
    void acceptIncident_requires_volunteer_role() throws Exception {
        UUID incidentId = UUID.randomUUID();

        mockMvc.perform(post("/api/incidents/{id}/accept", incidentId))
            .andExpect(status().isUnauthorized())
            .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"));

        mockMvc.perform(post("/api/incidents/{id}/accept", incidentId)
                .with(authentication(auth("USER"))))
            .andExpect(status().isForbidden())
            .andExpect(jsonPath("$.code").value("ACCESS_DENIED"));

        when(volunteerService.accept(any(), eq(incidentId)))
            .thenReturn(new VolunteerDtos.MissionResponse(
                UUID.randomUUID().toString(), "ACCEPTED", 4, null,
                Instant.now(), null, null, "PRIMARY_RESPONSE", "ok"
            ));

        mockMvc.perform(post("/api/incidents/{id}/accept", incidentId)
                .with(authentication(auth("USER", "VOLUNTEER"))))
            .andExpect(status().isOk())
            .andExpect(jsonPath("$.status").value("ACCEPTED"));
    }

    @Test
    void hospitalRecommendation_requires_ems_or_admin_and_hospitalEndpoints_return_enriched_dto() throws Exception {
        UUID incidentId = UUID.randomUUID();
        UUID hospitalId = UUID.randomUUID();

        mockMvc.perform(get("/api/hospitals/recommendation/{incidentId}", incidentId)
                .with(authentication(auth("USER"))))
            .andExpect(status().isForbidden());

        mockMvc.perform(get("/api/hospitals/recommendation/{incidentId}", incidentId)
                .with(authentication(auth("VOLUNTEER"))))
            .andExpect(status().isForbidden());

        mockMvc.perform(get("/api/hospitals/recommendation/{incidentId}", incidentId)
                .with(authentication(auth("HOSPITAL"))))
            .andExpect(status().isForbidden());

        when(smartErController.recommendations(incidentId)).thenReturn(List.of());
        mockMvc.perform(get("/api/hospitals/recommendation/{incidentId}", incidentId)
                .with(authentication(auth("EMS"))))
            .andExpect(status().isOk());

        HospitalDtos.HospitalResponse hospitalDto = new HospitalDtos.HospitalResponse(
            hospitalId.toString(), "DEMO • Nile Cardiac", 30.05, 31.24, 24, true,
            List.of("CARDIOLOGY"), List.of("CATH_LAB"), true, Instant.now()
        );
        when(hospitalService.getHospital(hospitalId)).thenReturn(hospitalDto);

        mockMvc.perform(get("/api/hospitals/{id}", hospitalId)
                .with(authentication(auth("USER"))))
            .andExpect(status().isOk())
            .andExpect(jsonPath("$.estimatedCongestion").value(24))
            .andExpect(jsonPath("$.sandboxData").value(true))
            .andExpect(jsonPath("$.specialties[0]").value("CARDIOLOGY"));
    }

    @Test
    void adminCreateHospital_returns_dto_and_blocks_non_admin() throws Exception {
        String body = """
            {"name":"Cairo Center","latitude":30.05,"longitude":31.23,"estimatedCongestion":20,"specialties":["CARDIOLOGY"],"resources":["CATH_LAB"]}
            """;

        mockMvc.perform(post("/api/admin/hospitals")
                .with(authentication(auth("EMS")))
                .contentType(MediaType.APPLICATION_JSON)
                .content(body))
            .andExpect(status().isForbidden());

        when(adminService.createHospital(any(), any())).thenReturn(new HospitalDtos.HospitalResponse(
            UUID.randomUUID().toString(), "Cairo Center", 30.05, 31.23, 20, true,
            List.of("CARDIOLOGY"), List.of("CATH_LAB"), false, Instant.now()
        ));

        mockMvc.perform(post("/api/admin/hospitals")
                .with(authentication(auth("ADMIN")))
                .contentType(MediaType.APPLICATION_JSON)
                .content(body))
            .andExpect(status().isCreated())
            .andExpect(jsonPath("$.name").value("Cairo Center"))
            .andExpect(jsonPath("$.estimatedCongestion").value(20))
            .andExpect(jsonPath("$.specialties[0]").value("CARDIOLOGY"))
            .andExpect(jsonPath("$.sandboxData").value(false));
    }

    @Test
    void emsAssignResponders_enforces_rbac_and_max_three_validation() throws Exception {
        UUID incidentId = UUID.randomUUID();

        mockMvc.perform(post("/api/ems/incidents/{id}/assign-responders", incidentId)
                .with(authentication(auth("VOLUNTEER")))
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"responders\":[{\"volunteerId\":\"" + UUID.randomUUID() + "\"}]}"))
            .andExpect(status().isForbidden());

        // 4 items violates @Size(min=1, max=3) -> 400 VALIDATION_ERROR
        String fourResponders = """
            {"responders":[
              {"volunteerId":"%s"},
              {"volunteerId":"%s"},
              {"volunteerId":"%s"},
              {"volunteerId":"%s"}
            ]}
            """.formatted(UUID.randomUUID(), UUID.randomUUID(), UUID.randomUUID(), UUID.randomUUID());

        mockMvc.perform(post("/api/ems/incidents/{id}/assign-responders", incidentId)
                .with(authentication(auth("EMS")))
                .contentType(MediaType.APPLICATION_JSON)
                .content(fourResponders))
            .andExpect(status().isBadRequest())
            .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"));

        when(emsService.assignResponders(any(), eq(incidentId), any())).thenReturn(
            new EmsDtos.IncidentDetail(
                new EmsDtos.IncidentSummary(incidentId.toString(), "CARDIAC", "RESPONDER_ASSIGNED", "CRITICAL",
                    new IncidentDtos.Location(30.04, 31.23), Instant.now()),
                "Urgent",
                List.of(),
                List.of(new IncidentDtos.IncidentResponderSummary(
                    UUID.randomUUID().toString(), "Responder 1", "ACCEPTED", "PRIMARY_RESPONSE", null, 3,
                    Instant.now(), Instant.now(), 30.045, 31.236
                ))
            )
        );

        mockMvc.perform(post("/api/ems/incidents/{id}/assign-responders", incidentId)
                .with(authentication(auth("EMS")))
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"responders\":[{\"volunteerId\":\"" + UUID.randomUUID() + "\"}]}"))
            .andExpect(status().isOk())
            .andExpect(jsonPath("$.responders", hasSize(1)))
            .andExpect(jsonPath("$.responders[0].taskType").value("PRIMARY_RESPONSE"));
    }

    @Test
    void mapFeed_requires_auth_and_supports_all_nine_roles_and_sandbox_status() throws Exception {
        mockMvc.perform(get("/api/map/feed"))
            .andExpect(status().isUnauthorized());

        when(mapService.getFeed(any(), any(), any())).thenReturn(new MapDtos.MapFeedResponse(
            MapService.PROTOTYPE_DISCLAIMER,
            Instant.now(),
            "EMS_ADMIN",
            List.of(), List.of(), List.of(), List.of(), List.of()
        ));

        for (String role : List.of("USER", "VOLUNTEER", "EMS", "HOSPITAL", "PHARMACIST", "LAB_STAFF", "BLOOD_BANK_STAFF", "DOCTOR", "ADMIN")) {
            mockMvc.perform(get("/api/map/feed")
                    .param("priority", "CRITICAL,HIGH")
                    .param("includeAeds", "true")
                    .with(authentication(auth("USER", role))))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.prototypeDisclaimer", containsString("prototype")));
        }

        when(analyticsService.sandboxAdapters()).thenReturn(List.of(
            new SandboxAdapterStatus("traffic_routing_eta", "Traffic ETA", "LOCAL_SANDBOX", true, "DEMO • LOCAL_SANDBOX", "Simulated")
        ));
        mockMvc.perform(get("/api/analytics/sandbox-status")
                .with(authentication(auth("USER"))))
            .andExpect(status().isOk())
            .andExpect(jsonPath("$[0].mode").value("LOCAL_SANDBOX"));
    }

    @Test
    void jwtBearerToken_and_globalExceptionHandlers_and_disasterTriageRbac_workEndToEnd() throws Exception {
        UUID userId = UUID.randomUUID();
        String emsJwt = jwtService.createAccessToken(userId, "ems@smartaid.local", List.of("USER", "EMS"));

        when(userAccountRepository.existsByIdAndEnabledTrue(userId)).thenReturn(true);
        when(mapService.getFeed(eq(userId), any(), any())).thenReturn(new MapDtos.MapFeedResponse(
            MapService.PROTOTYPE_DISCLAIMER, Instant.now(), "EMS_ADMIN",
            List.of(), List.of(), List.of(), List.of(), List.of()
        ));

        mockMvc.perform(get("/api/map/feed")
                .header("Authorization", "Bearer " + emsJwt))
            .andExpect(status().isOk())
            .andExpect(jsonPath("$.roleScope").value("EMS_ADMIN"));

        // Invalid UUID path param -> 400 INVALID_REQUEST (MethodArgumentTypeMismatchException)
        mockMvc.perform(get("/api/hospitals/not-a-uuid")
                .header("Authorization", "Bearer " + emsJwt))
            .andExpect(status().isBadRequest())
            .andExpect(jsonPath("$.code").value("INVALID_REQUEST"));

        // ResponseStatusException -> proper HTTP status instead of 500
        UUID targetUserId = UUID.randomUUID();
        when(adminService.updateUserStatus(any(), eq(targetUserId), eq(false)))
            .thenThrow(new ResponseStatusException(HttpStatus.NOT_FOUND, "User not found"));
        mockMvc.perform(patch("/api/admin/users/{id}/status", targetUserId)
                .with(authentication(auth("ADMIN")))
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"enabled\":false}"))
            .andExpect(status().isNotFound())
            .andExpect(jsonPath("$.code").value("NOT_FOUND"))
            .andExpect(jsonPath("$.message").value("User not found"));

        // Disaster triage RBAC: USER -> 403, VOLUNTEER -> 200
        UUID incId = UUID.randomUUID();
        mockMvc.perform(patch("/api/disaster/incidents/{id}/triage", incId)
                .with(authentication(auth("USER")))
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"triageTag\":\"RED\"}"))
            .andExpect(status().isForbidden());

        mockMvc.perform(patch("/api/disaster/incidents/{id}/triage", incId)
                .with(authentication(auth("VOLUNTEER")))
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"triageTag\":\"RED\",\"notes\":\"Immediate\"}"))
            .andExpect(status().isOk());

        verify(userAccountRepository, times(2)).existsByIdAndEnabledTrue(userId);
        verifyNoMoreInteractions(userAccountRepository);
    }

    @Test
    void tier5_adversarialValidation_and_protocolExceptions_return_safeStructuredResponses() throws Exception {
        UUID incidentId = UUID.randomUUID();

        // {"responders":[null]} -> 400 VALIDATION_ERROR instead of 500 NPE
        mockMvc.perform(post("/api/ems/incidents/{id}/assign-responders", incidentId)
                .with(authentication(auth("EMS")))
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"responders\":[null]}"))
            .andExpect(status().isBadRequest())
            .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"));

        // Out-of-bounds hospital latitude/congestion -> 400 VALIDATION_ERROR instead of 500 CHECK violation
        mockMvc.perform(post("/api/admin/hospitals")
                .with(authentication(auth("ADMIN")))
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"name\":\"Bad Coords\",\"latitude\":99.0,\"longitude\":31.2,\"estimatedCongestion\":150}"))
            .andExpect(status().isBadRequest())
            .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"));

        // Out-of-bounds disaster coordinates/radius -> 400 VALIDATION_ERROR
        mockMvc.perform(post("/api/disaster/activate")
                .with(authentication(auth("ADMIN")))
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"disasterType\":\"QUAKE\",\"disasterLevel\":\"HIGH\",\"affectedArea\":\"Zone\",\"centerLat\":-120.0,\"centerLng\":31.2,\"radiusKm\":0}"))
            .andExpect(status().isBadRequest())
            .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"));

        // Unsupported media type -> 415 UNSUPPORTED_MEDIA_TYPE
        mockMvc.perform(post("/api/admin/hospitals")
                .with(authentication(auth("ADMIN")))
                .contentType(MediaType.TEXT_PLAIN)
                .content("plain text"))
            .andExpect(status().isUnsupportedMediaType())
            .andExpect(jsonPath("$.code").value("UNSUPPORTED_MEDIA_TYPE"));

        // Unknown route -> 404 NOT_FOUND instead of 500
        mockMvc.perform(get("/api/does-not-exist")
                .with(authentication(auth("USER"))))
            .andExpect(status().isNotFound())
            .andExpect(jsonPath("$.code").value("NOT_FOUND"));
    }

    @Test
    void jwtBearerToken_forDisabledOrDeletedUser_isRejectedWith401Unauthenticated() throws Exception {
        UUID disabledId = UUID.randomUUID();
        UUID incidentId = UUID.randomUUID();
        String disabledJwt = jwtService.createAccessToken(
            disabledId, "disabled@smartaid.local", List.of("USER", "VOLUNTEER", "ADMIN"));
        when(userAccountRepository.existsByIdAndEnabledTrue(disabledId)).thenReturn(false);

        // @PreAuthorize("isAuthenticated()")
        mockMvc.perform(get("/api/map/feed")
                .header("Authorization", "Bearer " + disabledJwt))
            .andExpect(status().isUnauthorized())
            .andExpect(jsonPath("$.status").value(401))
            .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"))
            .andExpect(jsonPath("$.message").value("Authentication is required"))
            .andExpect(jsonPath("$.path").value("/api/map/feed"));

        // @PreAuthorize("hasRole('ADMIN')") -> must return 401 UNAUTHENTICATED, not 403 or 200
        mockMvc.perform(get("/api/admin/overview")
                .header("Authorization", "Bearer " + disabledJwt))
            .andExpect(status().isUnauthorized())
            .andExpect(jsonPath("$.status").value(401))
            .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"))
            .andExpect(jsonPath("$.path").value("/api/admin/overview"));

        // Filter-chain-only endpoint (no @PreAuthorize on IncidentController#mine)
        mockMvc.perform(get("/api/incidents/mine")
                .header("Authorization", "Bearer " + disabledJwt))
            .andExpect(status().isUnauthorized())
            .andExpect(jsonPath("$.status").value(401))
            .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"))
            .andExpect(jsonPath("$.path").value("/api/incidents/mine"));

        // @PreAuthorize("hasRole('VOLUNTEER')") mutation endpoint
        mockMvc.perform(post("/api/incidents/{id}/accept", incidentId)
                .header("Authorization", "Bearer " + disabledJwt))
            .andExpect(status().isUnauthorized())
            .andExpect(jsonPath("$.status").value(401))
            .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"))
            .andExpect(jsonPath("$.path").value("/api/incidents/" + incidentId + "/accept"));

        // Auth filter must reject before path-parameter UUID conversion (401, not 400 INVALID_REQUEST)
        mockMvc.perform(get("/api/hospitals/not-a-uuid")
                .header("Authorization", "Bearer " + disabledJwt))
            .andExpect(status().isUnauthorized())
            .andExpect(jsonPath("$.status").value(401))
            .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"))
            .andExpect(jsonPath("$.path").value("/api/hospitals/not-a-uuid"));

        UUID activeThenDisabledId = UUID.randomUUID();
        String activeThenDisabledJwt = jwtService.createAccessToken(
            activeThenDisabledId, "ems.revoked@smartaid.local", List.of("USER", "EMS"));
        when(userAccountRepository.existsByIdAndEnabledTrue(activeThenDisabledId)).thenReturn(true);
        when(mapService.getFeed(eq(activeThenDisabledId), any(), any())).thenReturn(new MapDtos.MapFeedResponse(
            MapService.PROTOTYPE_DISCLAIMER, Instant.now(), "EMS_ADMIN",
            List.of(), List.of(), List.of(), List.of(), List.of()
        ));

        mockMvc.perform(get("/api/map/feed")
                .header("Authorization", "Bearer " + activeThenDisabledJwt))
            .andExpect(status().isOk())
            .andExpect(jsonPath("$.roleScope").value("EMS_ADMIN"));

        when(userAccountRepository.existsByIdAndEnabledTrue(activeThenDisabledId)).thenReturn(false);

        mockMvc.perform(get("/api/map/feed")
                .header("Authorization", "Bearer " + activeThenDisabledJwt))
            .andExpect(status().isUnauthorized())
            .andExpect(jsonPath("$.status").value(401))
            .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"));

        verify(userAccountRepository, times(5)).existsByIdAndEnabledTrue(disabledId);
        verify(userAccountRepository, times(2)).existsByIdAndEnabledTrue(activeThenDisabledId);
        verifyNoMoreInteractions(userAccountRepository);
        verify(mapService, times(1)).getFeed(eq(activeThenDisabledId), any(), any());
        verifyNoMoreInteractions(mapService);
        verifyNoInteractions(adminService, incidentService, volunteerService, hospitalService);
    }

    @Test
    void jwtBearerToken_rejectsExpiredWrongKeyMalformedClaimsAndNonBearerHeaders_and_handlesEmptyRolesAndRepoFailureSafely() throws Exception {
        SecretKey signingKey = Keys.hmacShaKeyFor(jwtSecret.getBytes(StandardCharsets.UTF_8));
        SecretKey wrongKey = Keys.hmacShaKeyFor(
            "WrongSecretKeyUsedByAttackerAtLeast32BytesLong!".getBytes(StandardCharsets.UTF_8));

        UUID enabledUserId = UUID.randomUUID();
        when(userAccountRepository.existsByIdAndEnabledTrue(enabledUserId)).thenReturn(true);

        String expiredJwt = Jwts.builder()
            .subject(enabledUserId.toString())
            .claim("email", "enabled@smartaid.local")
            .claim("roles", List.of("USER", "ADMIN"))
            .issuedAt(Date.from(Instant.now().minusSeconds(120)))
            .expiration(Date.from(Instant.now().minusSeconds(60)))
            .signWith(signingKey)
            .compact();

        String wrongKeyJwt = Jwts.builder()
            .subject(enabledUserId.toString())
            .claim("roles", List.of("USER", "ADMIN"))
            .issuedAt(Date.from(Instant.now()))
            .expiration(Date.from(Instant.now().plusSeconds(300)))
            .signWith(wrongKey)
            .compact();

        String missingRolesJwt = Jwts.builder()
            .subject(enabledUserId.toString())
            .issuedAt(Date.from(Instant.now()))
            .expiration(Date.from(Instant.now().plusSeconds(300)))
            .signWith(signingKey)
            .compact();

        String stringRolesJwt = Jwts.builder()
            .subject(enabledUserId.toString())
            .claim("roles", "ADMIN")
            .issuedAt(Date.from(Instant.now()))
            .expiration(Date.from(Instant.now().plusSeconds(300)))
            .signWith(signingKey)
            .compact();

        String nonUuidSubJwt = Jwts.builder()
            .subject("not-a-uuid")
            .claim("roles", List.of("USER", "ADMIN"))
            .issuedAt(Date.from(Instant.now()))
            .expiration(Date.from(Instant.now().plusSeconds(300)))
            .signWith(signingKey)
            .compact();

        for (String headerValue : List.of(
                "Bearer " + expiredJwt,
                "Bearer " + wrongKeyJwt,
                "Bearer " + missingRolesJwt,
                "Bearer " + stringRolesJwt,
                "Bearer " + nonUuidSubJwt,
                "Bearer invalid.jwt.token",
                "Bearer ",
                "Bearer",
                "Basic dXNlcjpwYXNz")) {
            mockMvc.perform(get("/api/map/feed")
                    .header("Authorization", headerValue))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.status").value(401))
                .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"));
        }

        verifyNoInteractions(userAccountRepository);

        // Enabled user with empty roles list authenticates (200 on isAuthenticated()) and is denied ADMIN route (403)
        String emptyRolesJwt = jwtService.createAccessToken(enabledUserId, "empty.roles@smartaid.local", List.of());
        when(mapService.getFeed(eq(enabledUserId), any(), any())).thenReturn(new MapDtos.MapFeedResponse(
            MapService.PROTOTYPE_DISCLAIMER, Instant.now(), "CITIZEN",
            List.of(), List.of(), List.of(), List.of(), List.of()
        ));

        mockMvc.perform(get("/api/map/feed")
                .header("Authorization", "Bearer " + emptyRolesJwt))
            .andExpect(status().isOk())
            .andExpect(jsonPath("$.roleScope").value("CITIZEN"));

        mockMvc.perform(get("/api/admin/overview")
                .header("Authorization", "Bearer " + emptyRolesJwt))
            .andExpect(status().isForbidden())
            .andExpect(jsonPath("$.code").value("ACCESS_DENIED"));

        // Transient repository failure must fail closed (401 UNAUTHENTICATED, never 500 or authenticated)
        UUID failingLookupId = UUID.randomUUID();
        String failingLookupJwt = jwtService.createAccessToken(
            failingLookupId, "db.fail@smartaid.local", List.of("USER", "ADMIN"));
        when(userAccountRepository.existsByIdAndEnabledTrue(failingLookupId))
            .thenThrow(new DataAccessResourceFailureException("Simulated database unavailability"));

        mockMvc.perform(get("/api/admin/overview")
                .header("Authorization", "Bearer " + failingLookupJwt))
            .andExpect(status().isUnauthorized())
            .andExpect(jsonPath("$.status").value(401))
            .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"));

        verify(userAccountRepository, times(2)).existsByIdAndEnabledTrue(enabledUserId);
        verify(userAccountRepository, times(1)).existsByIdAndEnabledTrue(failingLookupId);
        verifyNoMoreInteractions(userAccountRepository);
        verify(mapService, times(1)).getFeed(eq(enabledUserId), any(), any());
        verifyNoMoreInteractions(mapService);
        verifyNoInteractions(adminService);
    }
}
