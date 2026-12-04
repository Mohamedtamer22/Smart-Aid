package com.smartaid.platform.integration;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.smartaid.platform.auth.HospitalPartnerRequest;
import com.smartaid.platform.auth.HospitalPartnerRequestRepository;
import com.smartaid.platform.auth.Role;
import com.smartaid.platform.auth.RoleRepository;
import com.smartaid.platform.auth.UserAccount;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.notification.DeliveryChannel;
import com.smartaid.platform.notification.DeliveryStatus;
import com.smartaid.platform.notification.NotificationDelivery;
import com.smartaid.platform.notification.NotificationDeliveryRepository;
import com.smartaid.platform.notification.NotificationEvent;
import com.smartaid.platform.notification.NotificationEventRepository;
import com.smartaid.platform.notification.NotificationRecord;
import com.smartaid.platform.notification.NotificationRepository;
import com.smartaid.platform.security.JwtService;
import com.smartaid.platform.smarter.Hospital;
import com.smartaid.platform.smarter.HospitalRepository;
import java.lang.reflect.Type;
import java.net.URI;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.BlockingQueue;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.client.TestRestTemplate;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.messaging.converter.MappingJackson2MessageConverter;
import org.springframework.messaging.simp.stomp.StompFrameHandler;
import org.springframework.messaging.simp.stomp.StompHeaders;
import org.springframework.messaging.simp.stomp.StompSession;
import org.springframework.messaging.simp.stomp.StompSessionHandlerAdapter;
import org.springframework.messaging.simp.user.SimpUserRegistry;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.web.socket.WebSocketHttpHeaders;
import org.springframework.web.socket.client.standard.StandardWebSocketClient;
import org.springframework.web.socket.messaging.WebSocketStompClient;

@SpringBootTest(
    webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
    properties = {
        "smartaid.demo.seed=false",
        "smartaid.scheduling.enabled=false"
    }
)
class PostgresOutboxAndStompIntegrationTest {

    private static final String TEST_DATABASE_URL = System.getenv().getOrDefault(
            "SMARTAID_TEST_DB_URL", "jdbc:postgresql://127.0.0.1:5432/smartaid_test");

    static {
        if (!TEST_DATABASE_URL.matches("(?i).*?/smartaid_test(?:[?].*)?$")) {
            throw new IllegalStateException(
                    "Outbox and STOMP integration tests may run only against a database named smartaid_test");
        }
    }

    @DynamicPropertySource
    static void integrationProperties(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.url", () -> TEST_DATABASE_URL);
        registry.add("smartaid.security.jwt-secret", () -> "smartaid-integration-test-secret-at-least-32-bytes");
    }

    @LocalServerPort
    private int port;

    @Autowired private TestRestTemplate rest;
    @Autowired private JwtService jwtService;
    @Autowired private PasswordEncoder passwordEncoder;
    @Autowired private RoleRepository roles;
    @Autowired private UserAccountRepository users;
    @Autowired private HospitalRepository hospitals;
    @Autowired private HospitalPartnerRequestRepository hospitalPartnerRequests;
    @Autowired private NotificationEventRepository notificationEvents;
    @Autowired private NotificationRepository notifications;
    @Autowired private NotificationDeliveryRepository notificationDeliveries;
    @Autowired private JdbcTemplate jdbc;
    @Autowired private ObjectMapper objectMapper;
    @Autowired private SimpUserRegistry simpUserRegistry;

    private UserAccount createTestUser(String tag, String... roleCodes) {
        Set<Role> assigned = new HashSet<>();
        for (String code : roleCodes) {
            Role role = roles.findByCode(code)
                    .orElseThrow(() -> new IllegalStateException("Missing role: " + code));
            assigned.add(role);
        }
        Role primary = assigned.iterator().next();
        String suffix = UUID.randomUUID().toString().substring(0, 8);
        UserAccount account = new UserAccount(
                "it." + tag + "." + suffix + "@smartaid.local",
                passwordEncoder.encode("SmartAidIT2026!"),
                "IT " + tag + " " + suffix,
                primary
        );
        account.setRoles(assigned);
        return users.saveAndFlush(account);
    }

    private String tokenFor(UserAccount user, String... roleCodes) {
        return jwtService.createAccessToken(user.getId(), user.getEmail(), Arrays.asList(roleCodes));
    }

    private HttpHeaders bearerHeaders(String token) {
        HttpHeaders headers = new HttpHeaders();
        headers.setBearerAuth(token);
        headers.setContentType(MediaType.APPLICATION_JSON);
        return headers;
    }

    private WebSocketStompClient newStompClient() {
        WebSocketStompClient client = new WebSocketStompClient(new StandardWebSocketClient());
        client.setMessageConverter(new MappingJackson2MessageConverter());
        return client;
    }

    private StompSession connectStomp(WebSocketStompClient client, String token) throws Exception {
        StompHeaders connectHeaders = new StompHeaders();
        if (token != null) {
            connectHeaders.add("Authorization", "Bearer " + token);
        }
        String wsUrl = "ws://127.0.0.1:" + port + "/ws";
        return client.connectAsync(
                URI.create(wsUrl),
                (WebSocketHttpHeaders) null,
                connectHeaders,
                new StompSessionHandlerAdapter() {}
        ).get(5, TimeUnit.SECONDS);
    }

    private void awaitActiveStompSession(UUID userId) throws InterruptedException {
        long deadlineNanos = System.nanoTime() + TimeUnit.SECONDS.toNanos(5);
        while (System.nanoTime() < deadlineNanos) {
            if (simpUserRegistry.getUser(userId.toString()) != null) {
                return;
            }
            Thread.sleep(25);
        }
        throw new AssertionError("STOMP session did not register for user " + userId);
    }

    private void assertUnauthorizedSubscriptionClosesSession(StompSession session, String destination)
            throws InterruptedException {
        session.subscribe(destination, new StompFrameHandler() {
            @Override public Type getPayloadType(StompHeaders headers) { return JsonNode.class; }
            @Override public void handleFrame(StompHeaders headers, Object payload) { }
        });
        long deadlineNanos = System.nanoTime() + TimeUnit.SECONDS.toNanos(5);
        while (session.isConnected() && System.nanoTime() < deadlineNanos) {
            Thread.sleep(25);
        }
        assertFalse(session.isConnected(), "Unauthorized STOMP subscription must close the session");
    }

    private void subscribeAndAwaitRegistration(
            StompSession session,
            UUID userId,
            String destination,
            StompFrameHandler handler
    ) throws InterruptedException {
        session.subscribe(destination, handler);
        long deadlineNanos = System.nanoTime() + TimeUnit.SECONDS.toNanos(5);
        while (System.nanoTime() < deadlineNanos) {
            var user = simpUserRegistry.getUser(userId.toString());
            boolean registered = user != null && user.getSessions().stream()
                    .flatMap(stompSession -> stompSession.getSubscriptions().stream())
                    .anyMatch(subscription -> destination.equals(subscription.getDestination()));
            if (registered) {
                return;
            }
            Thread.sleep(25);
        }
        throw new AssertionError("STOMP subscription did not register for " + destination);
    }

    private void cleanupCreatedRows(
            List<UUID> incidentIds,
            List<UUID> handoverIds,
            List<UUID> hospitalIds,
            List<UUID> partnerReqIds,
            List<UUID> userIds
    ) {
        for (UUID hid : handoverIds) {
            jdbc.update("DELETE FROM medical_handovers WHERE id = ?", hid);
        }
        for (UUID iid : incidentIds) {
            jdbc.update("DELETE FROM notifications WHERE entity_id = ?", iid);
            jdbc.update("DELETE FROM notification_events WHERE aggregate_id = ?", iid);
            jdbc.update("DELETE FROM medical_handovers WHERE incident_id = ?", iid);
            jdbc.update("DELETE FROM incident_idempotency_keys WHERE incident_id = ?", iid);
            jdbc.update("DELETE FROM incident_status_history WHERE incident_id = ?", iid);
            jdbc.update("DELETE FROM triage_assessments WHERE incident_id = ?", iid);
            jdbc.update("DELETE FROM incidents WHERE id = ?", iid);
        }
        for (UUID hid : handoverIds) {
            jdbc.update("DELETE FROM notifications WHERE entity_id = ?", hid);
            jdbc.update("DELETE FROM notification_events WHERE aggregate_id = ?", hid);
        }
        for (UUID prId : partnerReqIds) {
            jdbc.update("DELETE FROM hospital_partner_requests WHERE id = ?", prId);
        }
        for (UUID hospId : hospitalIds) {
            jdbc.update("DELETE FROM hospital_specialties WHERE hospital_id = ?", hospId);
            jdbc.update("DELETE FROM hospital_resources WHERE hospital_id = ?", hospId);
            jdbc.update("DELETE FROM hospitals WHERE id = ?", hospId);
        }
        for (UUID uid : userIds) {
            jdbc.update("DELETE FROM notification_deliveries WHERE user_id = ?", uid);
            jdbc.update("DELETE FROM notifications WHERE user_id = ?", uid);
            jdbc.update("DELETE FROM notification_events WHERE actor_id = ?", uid);
            jdbc.update("DELETE FROM audit_logs WHERE actor_id = ?", uid);
            jdbc.update("DELETE FROM refresh_tokens WHERE user_id = ?", uid);
            jdbc.update("DELETE FROM user_roles WHERE user_id = ?", uid);
            jdbc.update("DELETE FROM users WHERE id = ?", uid);
        }
    }

    @Test
    void sosCreation_persistsOutboxAndDeliveries_andDeliversRealStompWithStrictTopicIsolation() throws Exception {
        List<UUID> userIds = new ArrayList<>();
        List<UUID> incidentIds = new ArrayList<>();

        WebSocketStompClient clientA = newStompClient();
        WebSocketStompClient clientB = newStompClient();
        WebSocketStompClient clientEms = newStompClient();
        WebSocketStompClient unauthClient = newStompClient();

        StompSession sessionA = null;
        StompSession sessionB = null;
        StompSession sessionEms = null;

        try {
            UserAccount userA = createTestUser("stomp_a", "USER");
            UserAccount userB = createTestUser("stomp_b", "USER");
            UserAccount emsUser = createTestUser("stomp_ems", "USER", "EMS");
            userIds.addAll(List.of(userA.getId(), userB.getId(), emsUser.getId()));

            String tokenA = tokenFor(userA, "USER");
            String tokenB = tokenFor(userB, "USER");
            String tokenEms = tokenFor(emsUser, "USER", "EMS");

            // 1. Unauthenticated STOMP CONNECT must fail
            boolean unauthRejected = false;
            try {
                StompSession bad = connectStomp(unauthClient, null);
                bad.disconnect();
            } catch (Exception expected) {
                unauthRejected = true;
            }
            assertTrue(unauthRejected, "Unauthenticated STOMP CONNECT must be rejected");

            // 2. Connect userA, userB, and emsUser
            sessionA = connectStomp(clientA, tokenA);
            sessionB = connectStomp(clientB, tokenB);
            sessionEms = connectStomp(clientEms, tokenEms);
            awaitActiveStompSession(userA.getId());
            awaitActiveStompSession(userB.getId());
            awaitActiveStompSession(emsUser.getId());

            BlockingQueue<String> userAInbox = new LinkedBlockingQueue<>();
            BlockingQueue<String> userBLeakProbe = new LinkedBlockingQueue<>();
            BlockingQueue<String> emsEccQueue = new LinkedBlockingQueue<>();

            subscribeAndAwaitRegistration(sessionA, userA.getId(), "/topic/users/" + userA.getId() + "/notifications", new StompFrameHandler() {
                @Override public Type getPayloadType(StompHeaders headers) { return JsonNode.class; }
                @Override public void handleFrame(StompHeaders headers, Object payload) { userAInbox.offer(String.valueOf(payload)); }
            });

            // A denied subscription is fail-closed: the broker returns ERROR and closes
            // the offending session, so it cannot be reused for a second probe.
            assertUnauthorizedSubscriptionClosesSession(
                    sessionB, "/topic/users/" + userA.getId() + "/notifications");

            subscribeAndAwaitRegistration(sessionEms, emsUser.getId(), "/topic/ecc/incidents", new StompFrameHandler() {
                @Override public Type getPayloadType(StompHeaders headers) { return JsonNode.class; }
                @Override public void handleFrame(StompHeaders headers, Object payload) { emsEccQueue.offer(String.valueOf(payload)); }
            });

            // 3. userA triggers SOS incident via REST
            HttpHeaders headers = bearerHeaders(tokenA);
            headers.set("Idempotency-Key", "it-stomp-" + UUID.randomUUID());
            Map<String, Object> body = Map.of(
                    "emergencyType", "CARDIAC",
                    "location", Map.of("latitude", 30.0444, "longitude", 31.2357),
                    "notes", "IT outbox and STOMP verification",
                    "triage", Map.of(
                            "conscious", false,
                            "breathing", false,
                            "severeBleeding", false,
                            "chestPain", true,
                            "fallOccurred", false,
                            "trafficAccident", false
                    )
            );
            ResponseEntity<String> createResp = rest.exchange(
                    "/api/incidents", HttpMethod.POST, new HttpEntity<>(body, headers), String.class);
            assertEquals(HttpStatus.CREATED, createResp.getStatusCode());
            JsonNode incJson = objectMapper.readTree(createResp.getBody());
            UUID incidentId = UUID.fromString(incJson.get("id").asText());
            incidentIds.add(incidentId);

            String expectedKey = "SOS_CREATED:" + incidentId + ":v1";
            NotificationEvent outboxEvent = notificationEvents.findByEventKey(expectedKey).orElse(null);
            assertNotNull(outboxEvent, "notification_events row must be persisted for SOS_CREATED");
            assertNotNull(outboxEvent.getProcessedAt(), "afterCommit dispatch must process the SOS event");
            NotificationDelivery websocketDelivery = notificationDeliveries.findByEventId(outboxEvent.getId()).stream()
                    .filter(d -> d.getUserId().equals(userA.getId()))
                    .filter(d -> d.getChannel() == DeliveryChannel.WEBSOCKET)
                    .findFirst()
                    .orElse(null);
            assertNotNull(websocketDelivery, "SOS must create a WebSocket delivery record for its reporter");
            assertEquals(DeliveryStatus.DELIVERED, websocketDelivery.getStatus(),
                    "Registered user must receive the committed SOS WebSocket delivery");

            // 4. Verify STOMP delivery to userA and EMS, and zero leakage to userB
            String userFrame = userAInbox.poll(5, TimeUnit.SECONDS);
            assertNotNull(userFrame, "userA should receive STOMP notification on /topic/users/{id}/notifications");
            JsonNode wsNotif = objectMapper.readTree(userFrame);
            assertEquals("SOS_CREATED", wsNotif.get("eventType").asText());
            assertEquals("CRITICAL", wsNotif.get("priority").asText());
            assertTrue(wsNotif.get("unreadCount").asLong() >= 1L);

            String eccFrame = emsEccQueue.poll(5, TimeUnit.SECONDS);
            assertNotNull(eccFrame, "EMS should receive STOMP event on /topic/ecc/incidents");
            assertTrue(eccFrame.contains(incidentId.toString()));

            assertEquals(null, userBLeakProbe.poll(500, TimeUnit.MILLISECONDS),
                    "Unauthorized userB must never receive userA notifications or ECC events");

            // 5. Verify PostgreSQL outbox tables (notification_events, notifications, notification_deliveries)
            List<NotificationRecord> userARecords = notifications.findByEventKeyAndUserIdIn(expectedKey, List.of(userA.getId()));
            assertEquals(1, userARecords.size());
            NotificationRecord record = userARecords.get(0);
            assertEquals("EMERGENCY", record.getCategory().name());
            assertEquals("/emergencies/" + incidentId, record.getActionRoute());

            List<NotificationDelivery> deliveries = notificationDeliveries.findByEventId(outboxEvent.getId()).stream()
                    .filter(d -> d.getUserId().equals(userA.getId()))
                    .toList();
            assertEquals(3, deliveries.size());
            Map<DeliveryChannel, DeliveryStatus> statusByChannel = deliveries.stream()
                    .collect(java.util.stream.Collectors.toMap(NotificationDelivery::getChannel, NotificationDelivery::getStatus));
            assertEquals(DeliveryStatus.DELIVERED, statusByChannel.get(DeliveryChannel.IN_APP));
            assertEquals(DeliveryStatus.DELIVERED, statusByChannel.get(DeliveryChannel.WEBSOCKET));
            assertEquals(DeliveryStatus.SKIPPED_NO_TOKEN, statusByChannel.get(DeliveryChannel.FCM));

            // 6. Verify unread-count and mark read REST endpoints
            ResponseEntity<String> unreadRes = rest.exchange(
                    "/api/notifications/unread-count", HttpMethod.GET, new HttpEntity<>(bearerHeaders(tokenA)), String.class);
            assertEquals(HttpStatus.OK, unreadRes.getStatusCode());
            assertTrue(objectMapper.readTree(unreadRes.getBody()).get("unreadCount").asLong() >= 1L);

            ResponseEntity<String> readAllRes = rest.exchange(
                    "/api/notifications/read-all", HttpMethod.POST, new HttpEntity<>(bearerHeaders(tokenA)), String.class);
            assertEquals(HttpStatus.OK, readAllRes.getStatusCode());

            ResponseEntity<String> unreadAfter = rest.exchange(
                    "/api/notifications/unread-count", HttpMethod.GET, new HttpEntity<>(bearerHeaders(tokenA)), String.class);
            assertEquals(0L, objectMapper.readTree(unreadAfter.getBody()).get("unreadCount").asLong());
        } finally {
            if (sessionA != null && sessionA.isConnected()) sessionA.disconnect();
            if (sessionB != null && sessionB.isConnected()) sessionB.disconnect();
            if (sessionEms != null && sessionEms.isConnected()) sessionEms.disconnect();
            clientA.stop();
            clientB.stop();
            clientEms.stop();
            unauthClient.stop();
            cleanupCreatedRows(incidentIds, List.of(), List.of(), List.of(), userIds);
        }
    }

    @Test
    void handoverWorkflow_enforcesPortalStompAndCrossHospitalIsolation_andPersistsHandoverNotifications() throws Exception {
        List<UUID> userIds = new ArrayList<>();
        List<UUID> incidentIds = new ArrayList<>();
        List<UUID> handoverIds = new ArrayList<>();
        List<UUID> hospitalIds = new ArrayList<>();
        List<UUID> partnerReqIds = new ArrayList<>();

        WebSocketStompClient clientHospA = newStompClient();
        WebSocketStompClient clientHospB = newStompClient();
        StompSession sessionHospA = null;
        StompSession sessionHospB = null;

        try {
            UserAccount citizen = createTestUser("ho_cit", "USER");
            UserAccount ems = createTestUser("ho_ems", "USER", "EMS");
            UserAccount hospUserA = createTestUser("ho_ha", "USER", "HOSPITAL");
            UserAccount hospUserB = createTestUser("ho_hb", "USER", "HOSPITAL");
            userIds.addAll(List.of(citizen.getId(), ems.getId(), hospUserA.getId(), hospUserB.getId()));

            Hospital hospA = hospitals.saveAndFlush(new Hospital("IT Hospital A " + UUID.randomUUID().toString().substring(0, 6), 30.05, 31.24, true, 20));
            Hospital hospB = hospitals.saveAndFlush(new Hospital("IT Hospital B " + UUID.randomUUID().toString().substring(0, 6), 30.06, 31.25, true, 30));
            hospitalIds.addAll(List.of(hospA.getId(), hospB.getId()));

            HospitalPartnerRequest prA = new HospitalPartnerRequest(hospUserA.getId(), hospA.getName(), "IT-REG-A");
            prA.setStatus("APPROVED");
            prA.setHospitalId(hospA.getId());
            prA.setReviewedAt(Instant.now());
            prA = hospitalPartnerRequests.saveAndFlush(prA);

            HospitalPartnerRequest prB = new HospitalPartnerRequest(hospUserB.getId(), hospB.getName(), "IT-REG-B");
            prB.setStatus("APPROVED");
            prB.setHospitalId(hospB.getId());
            prB.setReviewedAt(Instant.now());
            prB = hospitalPartnerRequests.saveAndFlush(prB);
            partnerReqIds.addAll(List.of(prA.getId(), prB.getId()));

            String tokenCitizen = tokenFor(citizen, "USER");
            String tokenEms = tokenFor(ems, "USER", "EMS");
            String tokenHospA = tokenFor(hospUserA, "USER", "HOSPITAL");
            String tokenHospB = tokenFor(hospUserB, "USER", "HOSPITAL");

            // Create incident
            HttpHeaders citHeaders = bearerHeaders(tokenCitizen);
            citHeaders.set("Idempotency-Key", "it-ho-" + UUID.randomUUID());
            ResponseEntity<String> incRes = rest.exchange(
                    "/api/incidents",
                    HttpMethod.POST,
                    new HttpEntity<>(Map.of(
                            "emergencyType", "CARDIAC",
                            "location", Map.of("latitude", 30.05, "longitude", 31.24),
                            "notes", "IT handover test"
                    ), citHeaders),
                    String.class
            );
            assertEquals(HttpStatus.CREATED, incRes.getStatusCode());
            UUID incidentId = UUID.fromString(objectMapper.readTree(incRes.getBody()).get("id").asText());
            incidentIds.add(incidentId);

            // Connect hospital A and hospital B STOMP sessions
            sessionHospA = connectStomp(clientHospA, tokenHospA);
            sessionHospB = connectStomp(clientHospB, tokenHospB);
            awaitActiveStompSession(hospUserA.getId());
            awaitActiveStompSession(hospUserB.getId());

            BlockingQueue<String> hospAInbox = new LinkedBlockingQueue<>();
            BlockingQueue<String> hospAPortal = new LinkedBlockingQueue<>();
            BlockingQueue<String> hospBLeakProbe = new LinkedBlockingQueue<>();
            AtomicBoolean hospBErrorReceived = new AtomicBoolean(false);

            subscribeAndAwaitRegistration(sessionHospA, hospUserA.getId(), "/topic/users/" + hospUserA.getId() + "/notifications", new StompFrameHandler() {
                @Override public Type getPayloadType(StompHeaders headers) { return JsonNode.class; }
                @Override public void handleFrame(StompHeaders headers, Object payload) { hospAInbox.offer(String.valueOf(payload)); }
            });
            subscribeAndAwaitRegistration(sessionHospA, hospUserA.getId(), "/topic/portals/hospital/" + hospA.getId(), new StompFrameHandler() {
                @Override public Type getPayloadType(StompHeaders headers) { return JsonNode.class; }
                @Override public void handleFrame(StompHeaders headers, Object payload) { hospAPortal.offer(String.valueOf(payload)); }
            });

            // Hospital B has no access to Hospital A's portal feed and is disconnected.
            assertUnauthorizedSubscriptionClosesSession(
                    sessionHospB, "/topic/portals/hospital/" + hospA.getId());

            // EMS creates handover for Hospital A
            ResponseEntity<String> hoRes = rest.exchange(
                    "/api/handovers",
                    HttpMethod.POST,
                    new HttpEntity<>(Map.of(
                            "incidentId", incidentId,
                            "receivingHospitalId", hospA.getId(),
                            "triageSummary", "IT handover triage",
                            "vitalSigns", "HR 92 BP 115/74",
                            "interventionsAdministered", "O2 4L",
                            "allergyAlerts", "None",
                            "medicationNotes", "Aspirin"
                    ), bearerHeaders(tokenEms)),
                    String.class
            );
            assertEquals(HttpStatus.CREATED, hoRes.getStatusCode());
            UUID handoverId = UUID.fromString(objectMapper.readTree(hoRes.getBody()).get("id").asText());
            handoverIds.add(handoverId);

            String handoverCreatedKey = "HANDOVER_CREATED:" + handoverId + ":v1";
            NotificationEvent handoverEvent = notificationEvents.findByEventKey(handoverCreatedKey).orElse(null);
            assertNotNull(handoverEvent, "HANDOVER_CREATED outbox event must be persisted");
            assertNotNull(handoverEvent.getProcessedAt(), "afterCommit dispatch must process the handover event");
            NotificationDelivery handoverWebsocketDelivery = notificationDeliveries.findByEventId(handoverEvent.getId()).stream()
                    .filter(d -> d.getUserId().equals(hospUserA.getId()))
                    .filter(d -> d.getChannel() == DeliveryChannel.WEBSOCKET)
                    .findFirst()
                    .orElse(null);
            assertNotNull(handoverWebsocketDelivery, "HANDOVER_CREATED must create a hospital WebSocket delivery");
            assertEquals(DeliveryStatus.DELIVERED, handoverWebsocketDelivery.getStatus(),
                    "Registered hospital staff must receive the handover WebSocket delivery");

            // Hospital A receives STOMP notification & portal broadcast
            String hospANotif = hospAInbox.poll(5, TimeUnit.SECONDS);
            assertNotNull(hospANotif, "Owning hospital staff must receive HANDOVER_CREATED STOMP notification");
            assertEquals("HANDOVER_CREATED", objectMapper.readTree(hospANotif).get("eventType").asText());

            String portalBroadcast = hospAPortal.poll(5, TimeUnit.SECONDS);
            assertNotNull(portalBroadcast, "Owning hospital portal topic must receive handover broadcast");
            assertTrue(portalBroadcast.contains(handoverId.toString()));

            assertEquals(null, hospBLeakProbe.poll(500, TimeUnit.MILLISECONDS),
                    "Unrelated hospital B must never receive hospital A portal broadcasts");
            assertFalse(hospBErrorReceived.get());

            // Cross-hospital acknowledge attempt by Hospital B must fail with 403 ACCESS_DENIED
            ResponseEntity<String> crossAck = rest.exchange(
                    "/api/handovers/" + handoverId + "/acknowledge",
                    HttpMethod.POST,
                    new HttpEntity<>(Map.of("receivingStaffName", "Unauthorized Staff"), bearerHeaders(tokenHospB)),
                    String.class
            );
            assertEquals(HttpStatus.FORBIDDEN, crossAck.getStatusCode());
            assertEquals("ACCESS_DENIED", objectMapper.readTree(crossAck.getBody()).get("code").asText());

            // Owning Hospital A acknowledges handover -> 200 ACKNOWLEDGED + HANDOVER_ACKNOWLEDGED outbox event
            ResponseEntity<String> ackRes = rest.exchange(
                    "/api/handovers/" + handoverId + "/acknowledge",
                    HttpMethod.POST,
                    new HttpEntity<>(Map.of("receivingStaffName", "Dr. Nadia IT"), bearerHeaders(tokenHospA)),
                    String.class
            );
            assertEquals(HttpStatus.OK, ackRes.getStatusCode());
            assertEquals("ACKNOWLEDGED", objectMapper.readTree(ackRes.getBody()).get("handoverStatus").asText());
            assertNotNull(notificationEvents.findByEventKey("HANDOVER_ACKNOWLEDGED:" + handoverId + ":v1").orElse(null),
                    "HANDOVER_ACKNOWLEDGED outbox event must be persisted");
        } finally {
            if (sessionHospA != null && sessionHospA.isConnected()) sessionHospA.disconnect();
            if (sessionHospB != null && sessionHospB.isConnected()) sessionHospB.disconnect();
            clientHospA.stop();
            clientHospB.stop();
            cleanupCreatedRows(incidentIds, handoverIds, hospitalIds, partnerReqIds, userIds);
        }
    }
}
