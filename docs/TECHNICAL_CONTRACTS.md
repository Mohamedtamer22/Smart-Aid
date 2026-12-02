# Smart Aid technical contracts (derived from the code)

Derived by reading the source at commit 17eb39a plus the patch in this change. Nothing here was exercised against a running server or database.

## 1. Roles
`roles` table codes seen in migrations: CITIZEN, VOLUNTEER, EMS, ADMIN (V1), HOSPITAL (V6), DOCTOR (V8). Roles are read from the JWT `roles` claim and prefixed with `ROLE_`. Public registration assigns only citizen/volunteer-type roles (per `docs/SECURITY_REVIEW.md`).

## 2. REST API
Full table: `docs/API_ENDPOINTS_GENERATED.md` (117 endpoints, script extracted). Error body: `{timestamp,status,code,message,path,traceId}`. Auth endpoints are public through `SecurityConfig`; everything else needs a Bearer token. `POST /api/incidents` accepts an optional `Idempotency-Key` header.

## 3. Incident state machine (`IncidentStatus.allowedNext`)
| From | Allowed next |
|---|---|
| NEW | SEARCHING, CANCELLED |
| SEARCHING | RESPONDER_ASSIGNED, EMS_ASSIGNED, AMBULANCE_ASSIGNED, CANCELLED |
| RESPONDER_ASSIGNED | EMS_ASSIGNED, AMBULANCE_ASSIGNED, CANCELLED |
| EMS_ASSIGNED | AMBULANCE_ASSIGNED, HOSPITAL_SELECTED, CANCELLED |
| AMBULANCE_ASSIGNED | IN_TRANSIT, HOSPITAL_SELECTED, CANCELLED |
| IN_TRANSIT | HOSPITAL_SELECTED, AT_HOSPITAL, CANCELLED |
| HOSPITAL_SELECTED | AT_HOSPITAL, CANCELLED |
| AT_HOSPITAL | RESOLVED |
| RESOLVED, CANCELLED | none |
Who may change: coordinators (EMS/Admin) any allowed transition; the reporter only to CANCELLED, and only from NEW or SEARCHING. `assignResponder` requires SEARCHING.

## 4. Volunteer mission state machine (`MissionStatus`)
ACCEPTED -> ARRIVED or CANCELLED; ARRIVED -> COMPLETED or CANCELLED; COMPLETED and CANCELLED are final. Active = ACCEPTED or ARRIVED.

## 5. Real-time events
- Endpoint `/ws` (STOMP), broker prefix `/topic`.
- `CONNECT` must carry `Authorization: Bearer <jwt>`; otherwise `AccessDeniedException`.
- `SUBSCRIBE` is allowed only to `/topic/incidents/{uuid}` and only for the reporter, an EMS/Admin user, or a volunteer with a response row for that incident.
- Event: `/topic/incidents/{id}` carries `IncidentResponse {id, emergencyType, source, status, priority, location{latitude,longitude}, notes, createdAt}` after each status transition. With this patch it is sent after the transaction commits.
- Not covered: `SEND` frames are not restricted by the interceptor (no application destinations exist in the code I read).

## 6. Notification routing
| Trigger | Recipient | Type | Status |
|---|---|---|---|
| Incident created | reporter | EMERGENCY_ALERT | existing |
| Incident status changed by someone other than the reporter | reporter | STATUS_CHANGED | NEW in patch, untested |
| Disaster mode activated/deactivated | all enabled users | SYSTEM | existing call, previously broken (writes to a non-existent user); NEW fix inserts one row per enabled user, untested against PostgreSQL |
| Responder assigned, ambulance assigned, hospital recommended | (none) | enum values exist, nothing creates them | NOT BUILT |
Read API: `GET /api/notifications` (latest 100, own only), `PATCH /api/notifications/{id}/read`. New service method `unreadCount(userId)` exists but no endpoint exposes it yet.

## 7. Database
44 tables in V1-V8 (see `docs/CODE_AUDIT.md`). New in patch: `V9__notification_unread_index.sql` (partial index on unread notifications). V9 was NOT executed against PostgreSQL; syntax is plain `CREATE INDEX IF NOT EXISTS ... WHERE`.

## 8. Config contract changes in the patch
`ACCESS_TOKEN_MINUTES` default 1440 -> 60. Default CORS origins no longer include `*` or `192.168.*`; set `CORS_ALLOWED_ORIGINS` explicitly for LAN devices. Behind a reverse proxy set `server.forward-headers-strategy=native`; the auth rate limiter now uses the socket address only.
