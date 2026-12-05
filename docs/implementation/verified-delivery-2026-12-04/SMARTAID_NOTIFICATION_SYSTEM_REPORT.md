# Smart Aid — Notification System Report

## Architecture and durable truth

Notifications are persisted in `notifications`. Event production uses the transactional outbox `notification_events`, and per-channel results are recorded in `notification_deliveries`. The delivery ledger prevents a transient WebSocket or FCM failure from being mistaken for a missing notification.

The complete canonical event/recipient/channel matrix is maintained in [the notification routing matrix](docs/notification-matrix/NOTIFICATION_ROUTING_MATRIX.md). It defines 30 events across SOS/dispatch, disaster, blood, pharmacy, laboratory, and provider workflows.

## Access control and privacy

- STOMP connection authentication uses JWT, with server-side topic restrictions for user, ECC, incident, and organization data.
- Clients cannot publish arbitrary server-side events; unauthorized subscriptions are denied.
- User inbox reads and action targets remain behind REST authorization and ownership/organization checks.
- Notification payloads follow the zero-PHI rule: no medical profile, diagnosis, prescription, test value, or direct patient identity is allowed in push or lock-screen payloads.

## Client integration completed

**Angular:** the booted root dashboard now initializes `NotificationCenterService`, connects the authenticated real-time service, refreshes the durable inbox on connection/reconnection, exposes unread count/drawer UI, deduplicates messages, and routes notification actions to real dashboard tabs. Network failure is surfaced as an offline condition rather than an empty inbox.

**Flutter:** role shells mount the existing authenticated notification coordinator. Its REST invalidation/reconnect behavior and local routing complement its STOMP events; the test environment gates real Geolocator resources for determinism.

## Verified behavior

The backend outbox/STOMP PostgreSQL integration tests passed in the isolated database and cover persisted notifications/deliveries, allowed recipients, denied subscriptions, and handover isolation. New Angular unit tests verify inbox refresh after real-time connection and duplicate-event suppression; the complete Angular suite passed 25/25.

## External boundary

Without `FCM_CREDENTIALS_PATH`, the backend uses `SandboxFcmPushAdapter` and records sandbox outcomes rather than claiming push delivery. Live FCM/APNs delivery and Android notification presentation require external credentials and an available physical device or emulator.
