# Smart Aid — Realtime Events & STOMP WebSocket Contract (Reconciled, M0 / R1)

**Endpoint:** `/ws` (native STOMP 1.2 over raw WebSocket `ws://`/`wss://`, **no SockJS**)  
**Broker Prefix:** `/topic` (server-push only; client `SEND` frames are explicitly rejected)  
**Implementation Basis:** `WebSocketConfig.java`, `WebSocketAuthorizationInterceptor.java` (`P4-02` DONE, `3/3` unit tests pass), `NotificationOrchestratorService.java`.

---

## 1. Connection Authentication & Client `SEND` Policy

1. **Handshake:** `SecurityConfig` permits HTTP upgrade on `/ws/**`; authentication is enforced in `WebSocketAuthorizationInterceptor.preSend(...)`.
2. **`CONNECT` Frame:**
   - Must supply native header `Authorization: Bearer <accessToken>`.
   - Validates HMAC-SHA256 JWT signature, expiry, `roles` claim, UUID `sub`, and **`userAccountRepository.existsByIdAndEnabledTrue(userId)`** (failing closed on `DataAccessException` or disabled accounts).
   - Stores `UsernamePasswordAuthenticationToken(userId, null, authorities)` on the STOMP session.
3. **`SEND` Frame Restriction:** All client `StompCommand.SEND` frames throw `AccessDeniedException("Client STOMP SEND is not allowed")`. State changes occur exclusively through authenticated REST endpoints.

---

## 2. Authorized `SUBSCRIBE` Destinations (9 Server-Enforced Patterns)

| Destination | Server-Enforced Authorization (`WebSocketAuthorizationInterceptor`) | Payload / Purpose |
|---|---|---|
| `/topic/incidents/{incidentId}` | `ROLE_EMS` or `ROLE_ADMIN`, OR `incidents.existsByIdAndReporterId`, OR `responses.existsByIncidentIdAndVolunteerId`, OR assigned `DOCTOR` (`assigned_doctor_id`), OR approved `HOSPITAL` staff linked to `assigned_hospital_id` | Legacy `IncidentResponse` updates (`IncidentService.publishAfterCommit`) |
| `/topic/users/{userId}/notifications` | Strictly `principalUserId.equals(userId)` (own UUID only) | `UserNotificationEnvelope` (`notificationId`, `eventId`, `eventKey`, `eventType`, `notificationType`, `category`, `priority`, `title`, `body`, `entityType`, `entityId`, `actionRoute`, `unreadCount`, `read`, `createdAt`) |
| `/topic/ecc/incidents` | Strictly `ROLE_EMS` or `ROLE_ADMIN` | `EccIncidentFeedEnvelope` (new SOS, triage tags, responder counts, status changes) |
| `/topic/disaster` | Any authenticated STOMP user | `DisasterBroadcastEnvelope` (`DISASTER_MODE_ACTIVATED` / `DISASTER_MODE_DEACTIVATED`) |
| `/topic/portals/hospital/{hospitalId}` | `ROLE_ADMIN`, `ROLE_EMS`, or `ROLE_HOSPITAL` with `APPROVED` `hospital_partner_requests` matching `hospitalId` | `PortalQueueEnvelope` (incoming en-route cases, handovers, status updates) |
| `/topic/portals/pharmacy/{pharmacyId}` | `ROLE_ADMIN` or `ROLE_PHARMACIST` owning `pharmacies.owner_user_id` | `PortalQueueEnvelope` (orders, Rx verification, donations, assistance) |
| `/topic/portals/blood-bank/{bloodBankId}` | `ROLE_ADMIN` or `ROLE_BLOOD_BANK_STAFF` owning `blood_banks.owner_user_id` | `PortalQueueEnvelope` (urgent blood requests, donor offers) |
| `/topic/portals/laboratory/{labId}` | `ROLE_ADMIN` or `ROLE_LAB_STAFF` owning `laboratories.owner_user_id` | `PortalQueueEnvelope` (lab bookings, status & result queue) |
| `/topic/portals/doctor/{providerId}` | `ROLE_ADMIN` or `ROLE_DOCTOR` owning `medical_providers.owner_user_id` | `PortalQueueEnvelope` (provider appointments, assigned cases, handovers) |

---

## 3. Transactional After-Commit & Client Reconnect Resync Guarantees

1. **After-Commit Delivery:** `NotificationOrchestratorService` registers `TransactionSynchronization.afterCommit()` before invoking `NotificationDispatchExecutor`. Rolled-back transactions never emit STOMP frames or FCM pushes.
2. **Client Reconnect & Token Refresh (M2 Flutter & M3 Angular):**
   - Both clients must inject the latest refreshed JWT dynamically in `beforeConnect` (never pinning a stale token at socket construction).
   - Both clients reconnect on a `5s` delay and **must** invoke authoritative REST resync (`GET /api/notifications`, `GET /api/notifications/unread-count`, active incident/portal endpoints) on `onConnect` and every reconnect, deduplicating by `eventKey`/`notificationId`.
   - Angular suspends its 5s polling storm when STOMP is connected (`60s` safety heartbeat or fallback polling only when disconnected).
3. **Zero-PHI Summary Rule:** Broad/summary STOMP messages never embed full `medical_profiles`, lab result values, or clinical handover narratives beyond authorized role-scoped summaries; full clinical details are fetched over authenticated REST.
