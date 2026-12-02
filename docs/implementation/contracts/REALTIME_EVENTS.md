# Realtime events contract

Derived from the source at `main` `17eb39a` (READ-ONLY).

## Transport
- STOMP over WebSocket at `/ws`; broker prefix `/topic`.
- `CONNECT` must carry `Authorization: Bearer <jwt>`, otherwise `AccessDeniedException` (`WebSocketAuthorizationInterceptor`).

## Destinations and authorization
- `SUBSCRIBE` is allowed only to `/topic/incidents/{uuid}`, and only for: the incident's reporter, an EMS/ADMIN user, or a volunteer with a response row for that incident.
- No application `SEND` destinations exist in the code, so the interceptor restricts subscriptions only.

## Events (current, on `main`)
| Destination | Payload | Emitted |
|---|---|---|
| `/topic/incidents/{id}` | `IncidentResponse {id, emergencyType, source, status, priority, location{latitude,longitude}, notes, createdAt}` | after each status transition - currently published inside the DB transaction (known issue A3; after-commit fix exists on the closed `fixes/smartaid-review` branch) |

## Gaps vs the target design
- No per-user notification destination (e.g. `/topic/users/{id}/notifications`) exists yet.
- Event names for the planned unified system (SOS_CREATED, BLOOD_REQUEST_CREATED, ...) are defined in `NOTIFICATION_ROUTING.md`; none are emitted yet.
- Payloads must not carry sensitive patient data beyond what the subscriber is authorized to see (per the master directive); the current incident payload is scoped to incident fields only.
