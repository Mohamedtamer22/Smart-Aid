# Notification routing contract

Two sections: what exists on `main` `17eb39a` (READ-ONLY), and the target design required by the master directive (not built yet).

## 1. Current routing (`main`)

| Trigger | Recipient | Type | Notes |
|---|---|---|---|
| Incident created | reporter | EMERGENCY_ALERT | only notification actually emitted |
| Disaster mode activated/deactivated | intended: all users | SYSTEM | broken on `main`: writes to a hard-coded user id with no `users` row, FK fails at commit (A1; fix exists on the closed `fixes/smartaid-review` branch) |
| Status changed by someone else | reporter | STATUS_CHANGED | only on the closed branch, not on `main` |
| RESPONDER_ASSIGNED, INCIDENT_ACCEPTED, AMBULANCE_ASSIGNED, HOSPITAL_RECOMMENDED | (none) | enum values exist, nothing emits them | not built |

Read API: `GET /api/notifications` (latest 100, own only), `PATCH /api/notifications/{id}/read`. The `notifications.type` CHECK constraint allows 7 values; new types need a migration.

## 2. Target design (directive Phase 4, NOT built)

### Event catalog
- Emergency: SOS_CREATED, SOS_UPDATED, SOS_CANCELLED, VOLUNTEER_MATCHED, VOLUNTEER_ACCEPTED, VOLUNTEER_ARRIVED, EMS_ASSIGNED, AMBULANCE_ASSIGNED, HOSPITAL_ASSIGNED, DOCTOR_ASSIGNED, INCIDENT_STATUS_CHANGED
- Blood: BLOOD_REQUEST_CREATED, BLOOD_DONATION_OFFERED, BLOOD_REQUEST_UPDATED, BLOOD_DONATION_CONFIRMED
- Pharmacy: MEDICINE_REQUEST_CREATED, MEDICINE_DONATION_OFFERED, MEDICINE_DONATION_APPROVED, MEDICINE_ORDER_CONFIRMED, MEDICINE_ORDER_UPDATED
- Laboratory: LAB_APPOINTMENT_CREATED, LAB_APPOINTMENT_UPDATED, LAB_RESULT_AVAILABLE

### Recipient targeting (per directive)
- Emergency: eligible nearby volunteers; authorized EMS; assigned ambulance crew; selected/assigned hospital where appropriate; assigned doctor where appropriate; the incident owner.
- Blood: matching opted-in donors; relevant verified blood banks; request owner.
- Pharmacy: relevant verified pharmacies; authorized reviewers; request owner and beneficiary.
- Laboratory: assigned lab staff; the patient who owns the appointment.

### Required mechanics
1. Persist the notification record before broadcasting anything.
2. Transactional outbox: domain code writes an outbox row in the same transaction as the state change; a relay publishes after commit. No websocket/push from inside the transaction.
3. Delivery tracking: one delivery-attempt row per recipient per channel, with status and timestamps.
4. Retry handling for failed deliveries, with backoff.
5. Idempotency: a stable event key so a retried publication cannot duplicate a user-visible notification.
6. Authenticated WebSocket (already enforced for CONNECT; add a per-user destination with the same ownership checks).
7. FCM adapter for push. No FCM delivery may be claimed without credentials and a real device verification.
8. No sensitive patient data in global broadcasts or push payloads.

### Proposed new tables (for the upcoming migration PR)
- `notification_events(id, event_key unique, category, type, aggregate_id, payload jsonb, created_at)` - the outbox.
- `notification_deliveries(id, event_id FK, user_id FK, channel(WEBSOCKET|FCM), status, attempts, last_attempt_at, delivered_at, error)`.
Both additive; no existing table changes except possibly widening `notifications.type` values via a new CHECK.
