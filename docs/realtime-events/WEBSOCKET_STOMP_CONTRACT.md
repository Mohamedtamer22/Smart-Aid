# Smart Aid — WebSocket & STOMP Realtime Events Contract

**Transport Endpoint:** `/ws` (native STOMP 1.2 over raw WebSocket `ws://`/`wss://` — **no SockJS**, preserving compatibility with `mobile/lib/core/network/incident_socket.dart` `stomp_dart_client` and `@stomp/stompjs`)  
**Broker Prefix:** `/topic` (Spring `SimpleBroker` — plus `/app` prefix if future client-to-server commands are added; currently server-push only)  
**Allowed Origins:** Configured via `smartaid.security.cors-allowed-origins` (`CORS_ALLOWED_ORIGINS` env var; no `*` wildcard default)

---

## 1. Connection & Authentication Protocol

1. **Public Handshake Permit:** `SecurityConfig` permits HTTP upgrade on `/ws/**`, shifting authentication & authorization to `WebSocketAuthorizationInterceptor` (`ChannelInterceptor` on `clientInboundChannel`).
2. **Mandatory `CONNECT` Authentication:**
   - Every STOMP `CONNECT` frame **must** include native header `Authorization: Bearer <accessToken>`.
   - Missing, malformed, expired, or invalid JWT raises `AccessDeniedException`.
   - **Mandatory Phase 3 Security Parity Fix:** `WebSocketAuthorizationInterceptor.authenticate()` **must** verify `userAccountRepository.existsByIdAndEnabledTrue(userId)` (matching `JwtAuthenticationFilter`) so disabled/deleted accounts cannot open or hold active STOMP sessions.
   - The authenticated `UsernamePasswordAuthenticationToken(userId, null, authorities)` is stored on the `StompHeaderAccessor` user principal.

---

## 2. Authorized `SUBSCRIBE` Destinations & Ownership Rules

All `SUBSCRIBE` frames **must** pass strict server-side authorization in `WebSocketAuthorizationInterceptor.authorizeSubscription(accessor)`. Unknown destinations are denied (`AccessDeniedException`).

| STOMP Destination | Current Status | Allowed Subscribers (Server-Enforced) | Purpose |
| :--- | :---: | :--- | :--- |
| `/topic/incidents/{incidentId}` | **Implemented** *(extend in P4 for Hospital/Doctor)* | - Incident reporter (`incidents.existsByIdAndReporterId`)<br>- `ROLE_EMS` or `ROLE_ADMIN`<br>- Assigned volunteer (`responses.existsByIncidentIdAndVolunteerId`)<br>- *(Phase 4 addition)* Assigned hospital staff (`incidents.assigned_hospital_id`) or assigned doctor (`incidents.assigned_doctor_id`) | Per-incident status timeline, responder/ambulance ETA, hospital assignment updates |
| `/topic/users/{userId}/notifications` | **Target (Phase 4)** | Strictly `principalUserId.equals(userId)` (any role for their **own** UUID only) | Real-time personal inbox push, unread badge increment, role-matched SOS/Blood/Pharmacy/Lab/Doctor notifications |
| `/topic/ecc/incidents` | **Target (Phase 4)** | Strictly `ROLE_EMS` or `ROLE_ADMIN` | Live ECC dashboard feed for new SOS arrivals, priority escalations, triage tag changes, responder/ambulance updates |
| `/topic/disaster` | **Target (Phase 4)** | Any authenticated user | Immediate global banner sync on Disaster Mode activation/deactivation |
| `/topic/portals/hospital/{hospitalId}` | **Target (Phase 4)** | `ROLE_ADMIN`, `ROLE_EMS`, or `ROLE_HOSPITAL` verified by `hospital_partner_requests(user_id = principalUserId AND status = 'APPROVED' AND hospital_id = hospitalId)` | Hospital incoming en-route cases, handover alerts, capacity sync |
| `/topic/portals/pharmacy/{pharmacyId}` | **Target (Phase 4)** | `ROLE_ADMIN` or `ROLE_PHARMACIST` verified by `pharmacies(id = pharmacyId AND owner_user_id = principalUserId)` | New medicine orders, Rx verification queue, medicine donations/assistance alerts |
| `/topic/portals/blood-bank/{bloodBankId}` | **Target (Phase 4)** | `ROLE_ADMIN` or `ROLE_BLOOD_BANK_STAFF` verified by `blood_banks(id = bloodBankId AND owner_user_id = principalUserId)` | Urgent blood requests, matching donor offers |
| `/topic/portals/laboratory/{labId}` | **Target (Phase 4)** | `ROLE_ADMIN` or `ROLE_LAB_STAFF` verified by `laboratories(id = labId AND owner_user_id = principalUserId)` | New lab appointment bookings & sample collection updates |
| `/topic/portals/doctor/{providerId}` | **Target (Phase 4)** | `ROLE_ADMIN` or `ROLE_DOCTOR` verified by `medical_providers(id = providerId AND owner_user_id = principalUserId)` | New patient appointments & assigned emergency handover alerts |

> [!IMPORTANT]
> **Client `SEND` Restriction:** Unhandled STOMP `SEND` frames from clients must be blocked in `WebSocketAuthorizationInterceptor` (`StompCommand.SEND -> throw AccessDeniedException`) — all state mutations go through authenticated REST endpoints over HTTPS/JSON with Bean Validation and PostgreSQL transactions.

---

## 3. Event Payload Schemas

### 3.1 Existing `/topic/incidents/{incidentId}` Payload (Preserved Unchanged for Backward Compatibility)
Published by `IncidentService.publishAfterCommit(incident)`:
```json
{
  "id": "550e8400-e29b-41d4-a716-446655440000",
  "emergencyType": "CARDIAC",
  "source": "MANUAL",
  "status": "RESPONDER_ASSIGNED",
  "priority": "CRITICAL",
  "location": {
    "latitude": 30.0444,
    "longitude": 31.2357
  },
  "notes": "Chest pain reported",
  "createdAt": "2026-12-03T15:30:00Z"
}
```

### 3.2 User Notification Envelope — `/topic/users/{userId}/notifications`
Delivered after DB persistence of `notifications` + `notification_events`:
```json
{
  "notificationId": "a1b2c3d4-...",
  "eventId": "f9e8d7c6-...",
  "eventKey": "VOLUNTEER_ACCEPTED:550e8400-...:v1",
  "eventType": "VOLUNTEER_ACCEPTED",
  "notificationType": "RESPONDER_ASSIGNED",
  "category": "EMERGENCY",
  "priority": "HIGH",
  "title": "Responder En Route",
  "body": "A verified volunteer responder accepted your emergency request (ETA ~4 min).",
  "entityType": "INCIDENT",
  "entityId": "550e8400-e29b-41d4-a716-446655440000",
  "actionRoute": "/emergencies/550e8400-e29b-41d4-a716-446655440000",
  "unreadCount": 3,
  "read": false,
  "createdAt": "2026-12-03T15:31:10Z"
}
```
*Privacy Rule:* Public/broad summaries omit medical profile details (`allergies`, `medications`, `blood_type`, `resultSummary`). Full medical handover or lab result details are fetched only via authenticated REST endpoints.

### 3.3 ECC Incident Feed Envelope — `/topic/ecc/incidents`
```json
{
  "eventType": "SOS_CREATED",
  "incidentId": "550e8400-...",
  "emergencyType": "CARDIAC",
  "priority": "CRITICAL",
  "status": "SEARCHING",
  "triageTag": "RED",
  "latitude": 30.0444,
  "longitude": 31.2357,
  "assignedRespondersCount": 0,
  "occurredAt": "2026-12-03T15:30:00Z"
}
```

### 3.4 Disaster Broadcast Envelope — `/topic/disaster`
```json
{
  "eventType": "DISASTER_MODE_ACTIVATED",
  "active": true,
  "disasterType": "MASS_CASUALTY",
  "disasterLevel": "CRITICAL",
  "affectedArea": "Downtown Cairo",
  "activatedAt": "2026-12-03T15:40:00Z"
}
```

### 3.5 Organization Portal Queue Envelope — `/topic/portals/{portalType}/{orgId}`
```json
{
  "eventType": "MEDICINE_ORDER_CREATED",
  "portalType": "pharmacy",
  "organizationId": "99887766-...",
  "entityType": "MEDICINE_ORDER",
  "entityId": "11223344-...",
  "summary": "New emergency supply order awaiting review",
  "occurredAt": "2026-12-03T15:45:00Z"
}
```

---

## 4. Transactional After-Commit & Reconnect Resync Guarantees

1. **Zero Phantom Events (After-Commit Rule):**
   - Domain services **never** call `SimpMessagingTemplate.convertAndSend(...)` directly inside an uncommitted transaction before commit.
   - Instead, domain code inserts into `notification_events` + `notifications` + `notification_deliveries` within the ACID database transaction, and publishes via `TransactionSynchronizationManager.registerSynchronization(... afterCommit())` (or the `@TransactionalEventListener(phase = TransactionPhase.AFTER_COMMIT)` + outbox poller fallback).
   - If the database transaction rolls back, zero STOMP messages and zero FCM pushes leave the server.
2. **Delivery Tracking Update:**
   - Successful STOMP fan-out marks `notification_deliveries(channel = 'WEBSOCKET')` as `DELIVERED` with `delivered_at = now()`.
   - When no active STOMP session exists for `userId` (`SimpUserRegistry.getUser(...)` absent) or send fails, `notification_deliveries(channel = 'WEBSOCKET')` records `SKIPPED_OFFLINE` (distinct from FCM `SKIPPED_NO_TOKEN`), while the `IN_APP` row persists unread in PostgreSQL and `FCM` delivery handles mobile wake-up.
3. **Client Reconnect Contract (Angular & Flutter):**
   - Both clients use `5s` exponential/fixed STOMP reconnect delay and **must** invoke authoritative REST resync (`GET /api/notifications`, `GET /api/notifications/unread-count`, active incident/portal REST endpoints) upon initial `onConnect` and every reconnect to guarantee zero missed events across offline gaps.
   - While STOMP is healthy (`connected === true`), Angular suspends its 5s 23-call polling storm and only runs a lightweight 60s safety heartbeat or fallback polling when WebSocket is disconnected.
