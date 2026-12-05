package com.smartaid.platform.websocket;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.smartaid.platform.auth.HospitalPartnerRequestRepository;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.config.SecurityProperties;
import com.smartaid.platform.healthcare.BloodBankRepository;
import com.smartaid.platform.healthcare.LaboratoryRepository;
import com.smartaid.platform.healthcare.MedicalProviderRepository;
import com.smartaid.platform.healthcare.PharmacyRepository;
import com.smartaid.platform.incident.EmergencyType;
import com.smartaid.platform.incident.Incident;
import com.smartaid.platform.incident.IncidentRepository;
import com.smartaid.platform.security.JwtService;
import com.smartaid.platform.volunteer.EmergencyResponseRepository;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.messaging.Message;
import org.springframework.messaging.MessageChannel;
import org.springframework.messaging.simp.stomp.StompCommand;
import org.springframework.messaging.simp.stomp.StompHeaderAccessor;
import org.springframework.messaging.support.MessageBuilder;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;

class WebSocketAuthorizationInterceptorTest {
    private JwtService jwtService;
    private UserAccountRepository users;
    private IncidentRepository incidents;
    private EmergencyResponseRepository responses;
    private HospitalPartnerRequestRepository hospitalPartnerRequests;
    private PharmacyRepository pharmacies;
    private BloodBankRepository bloodBanks;
    private LaboratoryRepository laboratories;
    private MedicalProviderRepository medicalProviders;
    private WebSocketAuthorizationInterceptor interceptor;

    @BeforeEach
    void setUp() {
        jwtService = new JwtService(new SecurityProperties(
                "SmartAidTestSecretKeyMustBeAtLeast32BytesLong!", 60, 14, "http://localhost:*"));
        users = mock(UserAccountRepository.class);
        incidents = mock(IncidentRepository.class);
        responses = mock(EmergencyResponseRepository.class);
        hospitalPartnerRequests = mock(HospitalPartnerRequestRepository.class);
        pharmacies = mock(PharmacyRepository.class);
        bloodBanks = mock(BloodBankRepository.class);
        laboratories = mock(LaboratoryRepository.class);
        medicalProviders = mock(MedicalProviderRepository.class);

        interceptor = new WebSocketAuthorizationInterceptor(
                jwtService, users, incidents, responses, hospitalPartnerRequests,
                pharmacies, bloodBanks, laboratories, medicalProviders
        );
    }

    @Test
    void connect_verifiesEnabledUser_andRejectsDisabledOrDbErrorOrInvalidToken() {
        UUID activeId = UUID.randomUUID();
        UUID disabledId = UUID.randomUUID();
        String activeToken = jwtService.createAccessToken(activeId, "u@smartaid.local", List.of("USER", "EMS"));
        String disabledToken = jwtService.createAccessToken(disabledId, "d@smartaid.local", List.of("USER"));

        when(users.existsByIdAndEnabledTrue(activeId)).thenReturn(true);
        when(users.existsByIdAndEnabledTrue(disabledId)).thenReturn(false);

        StompHeaderAccessor connectAccessor = StompHeaderAccessor.create(StompCommand.CONNECT);
        connectAccessor.setNativeHeader("Authorization", "Bearer " + activeToken);
        connectAccessor.setLeaveMutable(true);
        Message<?> result = interceptor.preSend(MessageBuilder.createMessage(new byte[0], connectAccessor.getMessageHeaders()), mock(MessageChannel.class));
        assertNotNull(result);
        assertTrue(connectAccessor.getUser() instanceof UsernamePasswordAuthenticationToken);
        assertEquals(activeId, ((UsernamePasswordAuthenticationToken) connectAccessor.getUser()).getPrincipal());

        StompHeaderAccessor disabledAccessor = StompHeaderAccessor.create(StompCommand.CONNECT);
        disabledAccessor.setNativeHeader("Authorization", "Bearer " + disabledToken);
        assertThrows(AccessDeniedException.class, () ->
                interceptor.preSend(MessageBuilder.createMessage(new byte[0], disabledAccessor.getMessageHeaders()), mock(MessageChannel.class)));

        UUID dbFailId = UUID.randomUUID();
        String dbFailToken = jwtService.createAccessToken(dbFailId, "f@smartaid.local", List.of("USER"));
        when(users.existsByIdAndEnabledTrue(dbFailId)).thenThrow(new DataAccessResourceFailureException("DB down"));
        StompHeaderAccessor dbFailAccessor = StompHeaderAccessor.create(StompCommand.CONNECT);
        dbFailAccessor.setNativeHeader("Authorization", "Bearer " + dbFailToken);
        assertThrows(AccessDeniedException.class, () ->
                interceptor.preSend(MessageBuilder.createMessage(new byte[0], dbFailAccessor.getMessageHeaders()), mock(MessageChannel.class)));
    }

    @Test
    void clientSendFrame_isAlwaysBlocked() {
        StompHeaderAccessor sendAccessor = StompHeaderAccessor.create(StompCommand.SEND);
        sendAccessor.setDestination("/app/anything");
        sendAccessor.setUser(auth(UUID.randomUUID(), "USER"));

        assertThrows(AccessDeniedException.class, () ->
                interceptor.preSend(MessageBuilder.createMessage(new byte[0], sendAccessor.getMessageHeaders()), mock(MessageChannel.class)));
    }

    @Test
    void subscribe_enforcesStrictOwnershipAndRbacAcrossAllTopics() {
        UUID userA = UUID.randomUUID();
        UUID userB = UUID.randomUUID();
        UUID emsId = UUID.randomUUID();
        UUID adminId = UUID.randomUUID();
        UUID hospitalUserId = UUID.randomUUID();
        UUID doctorId = UUID.randomUUID();
        UUID pharmacistId = UUID.randomUUID();
        UUID bloodStaffId = UUID.randomUUID();
        UUID labStaffId = UUID.randomUUID();

        UUID incidentId = UUID.randomUUID();
        UUID hospitalId = UUID.randomUUID();
        UUID pharmacyId = UUID.randomUUID();
        UUID bloodBankId = UUID.randomUUID();
        UUID labId = UUID.randomUUID();
        UUID providerId = UUID.randomUUID();

        Incident inc = new Incident(userA, new EmergencyType("CARDIAC", "Cardiac"), 30.0, 31.0, null, "CRITICAL");
        inc.setId(incidentId);
        inc.setAssignedHospitalId(hospitalId);
        inc.setAssignedDoctorId(doctorId);

        when(incidents.existsByIdAndReporterId(incidentId, userA)).thenReturn(true);
        when(incidents.existsByIdAndAssignedDoctorId(incidentId, doctorId)).thenReturn(true);
        when(incidents.findById(incidentId)).thenReturn(Optional.of(inc));
        when(hospitalPartnerRequests.existsByUserIdAndHospitalIdAndStatus(hospitalUserId, hospitalId, "APPROVED")).thenReturn(true);
        when(pharmacies.existsByIdAndOwnerUserId(pharmacyId, pharmacistId)).thenReturn(true);
        when(bloodBanks.existsByIdAndOwnerUserId(bloodBankId, bloodStaffId)).thenReturn(true);
        when(laboratories.existsByIdAndOwnerUserId(labId, labStaffId)).thenReturn(true);
        when(medicalProviders.existsByIdAndOwnerUserId(providerId, doctorId)).thenReturn(true);

        // /topic/incidents/{id}
        assertAllowed(auth(userA, "USER"), "/topic/incidents/" + incidentId);
        assertAllowed(auth(emsId, "EMS"), "/topic/incidents/" + incidentId);
        assertAllowed(auth(hospitalUserId, "HOSPITAL"), "/topic/incidents/" + incidentId);
        assertAllowed(auth(doctorId, "DOCTOR"), "/topic/incidents/" + incidentId);
        assertDenied(auth(userB, "USER"), "/topic/incidents/" + incidentId);

        // /topic/users/{userId}/notifications
        assertAllowed(auth(userA, "USER"), "/topic/users/" + userA + "/notifications");
        assertDenied(auth(userB, "USER"), "/topic/users/" + userA + "/notifications");

        // /topic/ecc/incidents
        assertAllowed(auth(emsId, "EMS"), "/topic/ecc/incidents");
        assertAllowed(auth(adminId, "ADMIN"), "/topic/ecc/incidents");
        assertDenied(auth(userA, "USER"), "/topic/ecc/incidents");
        assertDenied(auth(hospitalUserId, "HOSPITAL"), "/topic/ecc/incidents");

        // /topic/disaster
        assertAllowed(auth(userA, "USER"), "/topic/disaster");

        // Portal topics
        assertAllowed(auth(hospitalUserId, "HOSPITAL"), "/topic/portals/hospital/" + hospitalId);
        assertAllowed(auth(emsId, "EMS"), "/topic/portals/hospital/" + hospitalId);
        assertDenied(auth(userA, "USER"), "/topic/portals/hospital/" + hospitalId);

        assertAllowed(auth(pharmacistId, "PHARMACIST"), "/topic/portals/pharmacy/" + pharmacyId);
        assertAllowed(auth(adminId, "ADMIN"), "/topic/portals/pharmacy/" + pharmacyId);
        assertDenied(auth(userA, "PHARMACIST"), "/topic/portals/pharmacy/" + pharmacyId);

        assertAllowed(auth(bloodStaffId, "BLOOD_BANK_STAFF"), "/topic/portals/blood-bank/" + bloodBankId);
        assertDenied(auth(userA, "BLOOD_BANK_STAFF"), "/topic/portals/blood-bank/" + bloodBankId);

        assertAllowed(auth(labStaffId, "LAB_STAFF"), "/topic/portals/laboratory/" + labId);
        assertDenied(auth(userA, "LAB_STAFF"), "/topic/portals/laboratory/" + labId);

        assertAllowed(auth(doctorId, "DOCTOR"), "/topic/portals/doctor/" + providerId);
        assertDenied(auth(userA, "DOCTOR"), "/topic/portals/doctor/" + providerId);

        // Unknown / malformed topics
        assertDenied(auth(adminId, "ADMIN"), "/topic/unknown/" + UUID.randomUUID());
        assertDenied(auth(adminId, "ADMIN"), "/topic/incidents/not-a-uuid");
    }

    private void assertAllowed(UsernamePasswordAuthenticationToken user, String destination) {
        StompHeaderAccessor accessor = StompHeaderAccessor.create(StompCommand.SUBSCRIBE);
        accessor.setDestination(destination);
        accessor.setUser(user);
        Message<?> result = interceptor.preSend(MessageBuilder.createMessage(new byte[0], accessor.getMessageHeaders()), mock(MessageChannel.class));
        assertNotNull(result);
    }

    private void assertDenied(UsernamePasswordAuthenticationToken user, String destination) {
        StompHeaderAccessor accessor = StompHeaderAccessor.create(StompCommand.SUBSCRIBE);
        accessor.setDestination(destination);
        accessor.setUser(user);
        assertThrows(AccessDeniedException.class, () ->
                interceptor.preSend(MessageBuilder.createMessage(new byte[0], accessor.getMessageHeaders()), mock(MessageChannel.class)));
    }

    private UsernamePasswordAuthenticationToken auth(UUID userId, String... roles) {
        return new UsernamePasswordAuthenticationToken(
                userId, null,
                java.util.Arrays.stream(roles).map(r -> new SimpleGrantedAuthority("ROLE_" + r)).toList());
    }
}
