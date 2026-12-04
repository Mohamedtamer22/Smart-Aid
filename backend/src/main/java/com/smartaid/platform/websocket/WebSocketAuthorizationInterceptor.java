package com.smartaid.platform.websocket;

import com.smartaid.platform.auth.HospitalPartnerRequestRepository;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.healthcare.BloodBankRepository;
import com.smartaid.platform.healthcare.LaboratoryRepository;
import com.smartaid.platform.healthcare.MedicalProviderRepository;
import com.smartaid.platform.healthcare.PharmacyRepository;
import com.smartaid.platform.incident.IncidentRepository;
import com.smartaid.platform.security.JwtService;
import com.smartaid.platform.volunteer.EmergencyResponseRepository;
import io.jsonwebtoken.Claims;
import java.util.List;
import java.util.Objects;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataAccessException;
import org.springframework.messaging.Message;
import org.springframework.messaging.MessageChannel;
import org.springframework.messaging.simp.stomp.StompCommand;
import org.springframework.messaging.simp.stomp.StompHeaderAccessor;
import org.springframework.messaging.support.ChannelInterceptor;
import org.springframework.messaging.support.MessageHeaderAccessor;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.stereotype.Component;

@Component
public class WebSocketAuthorizationInterceptor implements ChannelInterceptor {
    private static final Logger log = LoggerFactory.getLogger(WebSocketAuthorizationInterceptor.class);

    private static final String TOPIC_INCIDENTS_PREFIX = "/topic/incidents/";
    private static final String TOPIC_USERS_PREFIX = "/topic/users/";
    private static final String TOPIC_USERS_SUFFIX = "/notifications";
    private static final String TOPIC_ECC_INCIDENTS = "/topic/ecc/incidents";
    private static final String TOPIC_DISASTER = "/topic/disaster";
    private static final String TOPIC_PORTAL_HOSPITAL_PREFIX = "/topic/portals/hospital/";
    private static final String TOPIC_PORTAL_PHARMACY_PREFIX = "/topic/portals/pharmacy/";
    private static final String TOPIC_PORTAL_BLOOD_BANK_PREFIX = "/topic/portals/blood-bank/";
    private static final String TOPIC_PORTAL_LABORATORY_PREFIX = "/topic/portals/laboratory/";
    private static final String TOPIC_PORTAL_DOCTOR_PREFIX = "/topic/portals/doctor/";

    private final JwtService jwt;
    private final UserAccountRepository users;
    private final IncidentRepository incidents;
    private final EmergencyResponseRepository responses;
    private final HospitalPartnerRequestRepository hospitalPartnerRequests;
    private final PharmacyRepository pharmacies;
    private final BloodBankRepository bloodBanks;
    private final LaboratoryRepository laboratories;
    private final MedicalProviderRepository medicalProviders;

    public WebSocketAuthorizationInterceptor(
            JwtService jwt,
            UserAccountRepository users,
            IncidentRepository incidents,
            EmergencyResponseRepository responses,
            HospitalPartnerRequestRepository hospitalPartnerRequests,
            PharmacyRepository pharmacies,
            BloodBankRepository bloodBanks,
            LaboratoryRepository laboratories,
            MedicalProviderRepository medicalProviders
    ) {
        this.jwt = jwt;
        this.users = users;
        this.incidents = incidents;
        this.responses = responses;
        this.hospitalPartnerRequests = hospitalPartnerRequests;
        this.pharmacies = pharmacies;
        this.bloodBanks = bloodBanks;
        this.laboratories = laboratories;
        this.medicalProviders = medicalProviders;
    }

    @Override
    public Message<?> preSend(Message<?> message, MessageChannel channel) {
        // Retrieve the original accessor instead of wrapping the message. The
        // original carries Spring's user-change callback, which persists the
        // authenticated CONNECT principal for subsequent STOMP frames.
        StompHeaderAccessor accessor = MessageHeaderAccessor.getAccessor(message, StompHeaderAccessor.class);
        if (accessor == null) return message;
        if (StompCommand.CONNECT.equals(accessor.getCommand())) {
            authenticate(accessor);
        }
        if (StompCommand.SEND.equals(accessor.getCommand())) {
            throw new AccessDeniedException("Client STOMP SEND is not allowed");
        }
        if (StompCommand.SUBSCRIBE.equals(accessor.getCommand())) {
            authorizeSubscription(accessor);
        }
        return message;
    }

    private void authenticate(StompHeaderAccessor accessor) {
        String header = accessor.getFirstNativeHeader("Authorization");
        if (header == null || !header.startsWith("Bearer ")) {
            throw new AccessDeniedException("Missing WebSocket access token");
        }
        try {
            Claims claims = jwt.parse(header.substring(7));
            Object rawRoles = claims.get("roles");
            if (!(rawRoles instanceof List<?> roleList)) {
                throw new AccessDeniedException("Invalid WebSocket access token");
            }
            UUID userId = UUID.fromString(claims.getSubject());
            if (!users.existsByIdAndEnabledTrue(userId)) {
                throw new AccessDeniedException("Account is disabled or unavailable");
            }
            List<SimpleGrantedAuthority> authorities = roleList.stream()
                    .filter(Objects::nonNull)
                    .filter(String.class::isInstance)
                    .map(String.class::cast)
                    .map(String::trim)
                    .filter(role -> !role.isEmpty())
                    .map(role -> new SimpleGrantedAuthority("ROLE_" + role))
                    .toList();
            accessor.setUser(new UsernamePasswordAuthenticationToken(userId, null, authorities));
        } catch (AccessDeniedException denied) {
            throw denied;
        } catch (DataAccessException ex) {
            log.warn("Account verification failed during WebSocket CONNECT; failing closed", ex);
            throw new AccessDeniedException("WebSocket authentication unavailable");
        } catch (RuntimeException invalid) {
            throw new AccessDeniedException("Invalid WebSocket access token");
        }
    }

    private void authorizeSubscription(StompHeaderAccessor accessor) {
        if (!(accessor.getUser() instanceof UsernamePasswordAuthenticationToken user)
                || !(user.getPrincipal() instanceof UUID userId)) {
            throw new AccessDeniedException("WebSocket authentication required");
        }
        String destination = accessor.getDestination();
        if (destination == null || destination.isBlank()) {
            throw new AccessDeniedException("Subscription is not allowed");
        }

        if (TOPIC_ECC_INCIDENTS.equals(destination)) {
            if (!hasAnyRole(user, "EMS", "ADMIN")) {
                throw new AccessDeniedException("ECC feed access is not allowed");
            }
            return;
        }

        if (TOPIC_DISASTER.equals(destination)) {
            return;
        }

        if (destination.startsWith(TOPIC_INCIDENTS_PREFIX)) {
            UUID incidentId = parseUuidSuffix(destination, TOPIC_INCIDENTS_PREFIX, "Invalid incident subscription");
            boolean allowed = hasAnyRole(user, "EMS", "ADMIN")
                    || incidents.existsByIdAndReporterId(incidentId, userId)
                    || responses.existsByIncidentIdAndVolunteerId(incidentId, userId)
                    || (hasRole(user, "DOCTOR") && incidents.existsByIdAndAssignedDoctorId(incidentId, userId))
                    || (hasRole(user, "HOSPITAL") && isAssignedHospitalStaff(incidentId, userId));
            if (!allowed) {
                throw new AccessDeniedException("Incident access is not allowed");
            }
            return;
        }

        if (destination.startsWith(TOPIC_USERS_PREFIX) && destination.endsWith(TOPIC_USERS_SUFFIX)) {
            String rawId = destination.substring(
                    TOPIC_USERS_PREFIX.length(),
                    destination.length() - TOPIC_USERS_SUFFIX.length()
            );
            UUID targetUserId = parseUuid(rawId, "Invalid user notifications subscription");
            if (!userId.equals(targetUserId)) {
                throw new AccessDeniedException("Cannot subscribe to another user's notifications");
            }
            return;
        }

        if (destination.startsWith(TOPIC_PORTAL_HOSPITAL_PREFIX)) {
            UUID hospitalId = parseUuidSuffix(destination, TOPIC_PORTAL_HOSPITAL_PREFIX, "Invalid hospital portal subscription");
            boolean allowed = hasAnyRole(user, "ADMIN", "EMS")
                    || (hasRole(user, "HOSPITAL")
                    && hospitalPartnerRequests.existsByUserIdAndHospitalIdAndStatus(userId, hospitalId, "APPROVED"));
            if (!allowed) {
                throw new AccessDeniedException("Hospital portal access is not allowed");
            }
            return;
        }

        if (destination.startsWith(TOPIC_PORTAL_PHARMACY_PREFIX)) {
            UUID pharmacyId = parseUuidSuffix(destination, TOPIC_PORTAL_PHARMACY_PREFIX, "Invalid pharmacy portal subscription");
            boolean allowed = hasRole(user, "ADMIN")
                    || (hasRole(user, "PHARMACIST") && pharmacies.existsByIdAndOwnerUserId(pharmacyId, userId));
            if (!allowed) {
                throw new AccessDeniedException("Pharmacy portal access is not allowed");
            }
            return;
        }

        if (destination.startsWith(TOPIC_PORTAL_BLOOD_BANK_PREFIX)) {
            UUID bloodBankId = parseUuidSuffix(destination, TOPIC_PORTAL_BLOOD_BANK_PREFIX, "Invalid blood bank portal subscription");
            boolean allowed = hasRole(user, "ADMIN")
                    || (hasRole(user, "BLOOD_BANK_STAFF") && bloodBanks.existsByIdAndOwnerUserId(bloodBankId, userId));
            if (!allowed) {
                throw new AccessDeniedException("Blood bank portal access is not allowed");
            }
            return;
        }

        if (destination.startsWith(TOPIC_PORTAL_LABORATORY_PREFIX)) {
            UUID labId = parseUuidSuffix(destination, TOPIC_PORTAL_LABORATORY_PREFIX, "Invalid laboratory portal subscription");
            boolean allowed = hasRole(user, "ADMIN")
                    || (hasRole(user, "LAB_STAFF") && laboratories.existsByIdAndOwnerUserId(labId, userId));
            if (!allowed) {
                throw new AccessDeniedException("Laboratory portal access is not allowed");
            }
            return;
        }

        if (destination.startsWith(TOPIC_PORTAL_DOCTOR_PREFIX)) {
            UUID providerId = parseUuidSuffix(destination, TOPIC_PORTAL_DOCTOR_PREFIX, "Invalid doctor portal subscription");
            boolean allowed = hasRole(user, "ADMIN")
                    || (hasRole(user, "DOCTOR") && medicalProviders.existsByIdAndOwnerUserId(providerId, userId));
            if (!allowed) {
                throw new AccessDeniedException("Doctor portal access is not allowed");
            }
            return;
        }

        throw new AccessDeniedException("Subscription is not allowed");
    }

    private boolean isAssignedHospitalStaff(UUID incidentId, UUID userId) {
        return incidents.findById(incidentId)
                .map(com.smartaid.platform.incident.Incident::getAssignedHospitalId)
                .filter(hospitalId -> hospitalPartnerRequests.existsByUserIdAndHospitalIdAndStatus(userId, hospitalId, "APPROVED"))
                .isPresent();
    }

    private UUID parseUuidSuffix(String destination, String prefix, String errorMessage) {
        return parseUuid(destination.substring(prefix.length()), errorMessage);
    }

    private UUID parseUuid(String raw, String errorMessage) {
        if (raw == null || raw.isBlank() || raw.contains("/")) {
            throw new AccessDeniedException(errorMessage);
        }
        try {
            return UUID.fromString(raw);
        } catch (IllegalArgumentException invalid) {
            throw new AccessDeniedException(errorMessage);
        }
    }

    private boolean hasRole(UsernamePasswordAuthenticationToken user, String roleCode) {
        String expected = "ROLE_" + roleCode;
        return user.getAuthorities().stream().anyMatch(a -> expected.equals(a.getAuthority()));
    }

    private boolean hasAnyRole(UsernamePasswordAuthenticationToken user, String... roleCodes) {
        for (String roleCode : roleCodes) {
            if (hasRole(user, roleCode)) {
                return true;
            }
        }
        return false;
    }
}
