# Smart Aid — Unified Notification Routing & Privacy Matrix

**Architecture:** Persistent `notifications` + Transactional Outbox (`notification_events`) + Channel Delivery Ledger (`notification_deliveries`) + Authenticated STOMP WebSocket + FCM Adapter + Android High-Priority Local Channels.

---

## 1. Zero-PHI & Medical Privacy Rules (Mandatory Across All Channels)

1. **Push Payload Prohibition (FCM / APNs / Lock-Screen Preview):**
   - Push notifications **must never** contain: patient name/email/phone, blood type (`medical_profiles`), allergies, medications, diagnosis/triage symptoms, lab test result values, prescription drug names, or chief complaints.
   - Permitted push payload contains only **non-sensitive alert titles/bodies** + routing identifiers (`notificationId`, `eventType`, `entityType`, `entityId`, `actionRoute`, `priority`).
   - Example **FORBIDDEN** FCM payload: `"Patient Ahmed (O-, Penicillin allergy) has Troponin-I 2.4 ng/mL"`
   - Example **ALLOWED** FCM payload:
     ```json
     {
       "notification": {
         "title": "Laboratory Result Ready",
         "body": "A new laboratory report is available in your Smart Aid account."
       },
       "data": {
         "eventType": "LAB_RESULT_AVAILABLE",
         "entityType": "LAB_APPOINTMENT",
         "entityId": "b7b2d18c-...",
         "actionRoute": "/healthcare/labs/appointments/b7b2d18c-...",
         "priority": "NORMAL"
       }
     }
     ```
2. **Authenticated Fetch on Open:** Clicking a push/local/in-app notification navigates to `actionRoute` and fetches clinical details strictly over HTTPS + JWT Bearer token after server-side RBAC/ownership checks.

---

## 2. Complete Event Routing Matrix (30 Canonical Events)

*Backward Compatibility & Deterministic Type Mapping:* `NotificationType` Java enum and V10 `notifications.type` CHECK preserve all 7 legacy types (`EMERGENCY_ALERT`, `RESPONDER_ASSIGNED`, `INCIDENT_ACCEPTED`, `AMBULANCE_ASSIGNED`, `HOSPITAL_RECOMMENDED`, `STATUS_CHANGED`, `SYSTEM`) and add the unified canonical types below. Every emitted row stores the exact `notifications.type` listed in the matrix while `notification_events.event_type` stores the canonical 1-of-30 routing code. Legacy Flutter/unit-test handlers keep falling back gracefully on unknown types.

### 2.1 Emergency SOS, Dispatch, EMS, Ambulance, Hospital & Handover (14 Events)

| # | `event_type` | `notifications.type` | Priority | Trigger Condition | Exact Server-Side Recipients | Channels | `action_route` |
| :---: | :--- | :--- | :---: | :--- | :--- | :--- | :--- |
| 1 | `SOS_CREATED` | `EMERGENCY_ALERT` | **CRITICAL** | Citizen creates manual SOS (`POST /api/incidents`) | 1. Reporter (confirmation)<br>2. All `EMS` & `ADMIN` operators<br>3. Eligible nearby verified+available+certified+skill-matched `VOLUNTEER`s within `maximumRadiusKm` | `IN_APP`, `WEBSOCKET` (`/topic/ecc/incidents` + user topic), `FCM` | `/emergencies/{incidentId}` (Citizen/Volunteer) / `/ecc?incident={id}` (ECC) |
| 2 | `SOS_UPDATED` | `STATUS_CHANGED` | **HIGH** | Incident triage tag (`RED`/`YELLOW`/`GREEN`/`BLACK`) or details updated | Reporter + assigned responders + `EMS` coordinators | `IN_APP`, `WEBSOCKET` | `/emergencies/{incidentId}` |
| 3 | `SOS_CANCELLED` | `STATUS_CHANGED` | **HIGH** | Incident cancelled by reporter or coordinator | Reporter (if coordinator cancelled) + all assigned volunteers + assigned ambulance/hospital/doctor + `EMS` | `IN_APP`, `WEBSOCKET`, `FCM` | `/emergencies/{incidentId}` |
| 4 | `VOLUNTEER_MATCHED` | `EMERGENCY_ALERT` | **CRITICAL** | Smart Dispatch identifies eligible nearby volunteer(s) on `SEARCHING` / `RESPONDER_ASSIGNED` | Targeted eligible nearby `VOLUNTEER`s (not already on active mission, skill + cert valid) | `IN_APP`, `WEBSOCKET`, `FCM` | `/volunteer/nearby` |
| 5 | `VOLUNTEER_ACCEPTED` | `INCIDENT_ACCEPTED` | **HIGH** | Volunteer self-accepts OR EMS assigns responder(s) | Incident reporter + `EMS` coordinators + assigned volunteer(s) | `IN_APP`, `WEBSOCKET`, `FCM` | `/emergencies/{incidentId}` |
| 6 | `VOLUNTEER_ARRIVED` | `RESPONDER_ASSIGNED` | **HIGH** | Volunteer updates mission to `ARRIVED` | Incident reporter + `EMS` coordinators + other assigned co-responders | `IN_APP`, `WEBSOCKET`, `FCM` | `/emergencies/{incidentId}` |
| 7 | `VOLUNTEER_COMPLETED` | `STATUS_CHANGED` | **NORMAL** | Volunteer updates mission to `COMPLETED` or `CANCELLED` | Incident reporter + `EMS` coordinators | `IN_APP`, `WEBSOCKET` | `/emergencies/{incidentId}` |
| 8 | `EMS_ASSIGNED` | `EMS_ASSIGNED` | **HIGH** | EMS claims incident (`POST /api/ems/incidents/{id}/assign`) | Incident reporter + assigned volunteers | `IN_APP`, `WEBSOCKET`, `FCM` | `/emergencies/{incidentId}` |
| 9 | `AMBULANCE_ASSIGNED` | `AMBULANCE_ASSIGNED` | **HIGH** | EMS assigns ambulance to incident (`assign-ambulance`) | Incident reporter + assigned volunteers + `EMS` + assigned `HOSPITAL` (if selected) | `IN_APP`, `WEBSOCKET`, `FCM` | `/emergencies/{incidentId}` |
| 10 | `HOSPITAL_ASSIGNED` | `HOSPITAL_RECOMMENDED` | **HIGH** | EMS selects receiving hospital (`select-hospital`) | Verified `HOSPITAL` staff linked to `hospital_id` + Incident reporter + assigned ambulance/responders | `IN_APP`, `WEBSOCKET`, `FCM` | `/portals/hospital?incident={id}` (Hospital) / `/emergencies/{id}` (Citizen) |
| 11 | `DOCTOR_ASSIGNED` | `DOCTOR_ASSIGNED` | **HIGH** | EMS/Hospital assigns on-duty doctor to incident (`assign-doctor`) | Assigned `DOCTOR` (`assigned_doctor_id`) + `EMS` + receiving `HOSPITAL` | `IN_APP`, `WEBSOCKET`, `FCM` | `/portals/doctor?incident={id}` |
| 12 | `INCIDENT_STATUS_CHANGED` | `STATUS_CHANGED` | **HIGH** | Any transition (`IN_TRANSIT`, `AT_HOSPITAL`, `RESOLVED`, etc.) | Reporter (when actor != reporter) + assigned responders + assigned hospital + assigned doctor + `EMS` | `IN_APP`, `WEBSOCKET`, `FCM` | `/emergencies/{incidentId}` |
| 13 | `HANDOVER_CREATED` | `HANDOVER_CREATED` | **CRITICAL** | EMS submits clinical handover (`POST /api/handovers`) | Receiving `HOSPITAL` staff + assigned `DOCTOR` | `IN_APP`, `WEBSOCKET`, `FCM` | `/portals/hospital?handover={id}` |
| 14 | `HANDOVER_ACKNOWLEDGED` | `HANDOVER_ACKNOWLEDGED` | **NORMAL** | Hospital/Doctor acknowledges handover | Submitting `EMS` responder + `EMS` coordinators | `IN_APP`, `WEBSOCKET` | `/ecc?incident={incidentId}` |

### 2.2 Disaster Management (2 Events)

| # | `event_type` | `notifications.type` | Priority | Trigger Condition | Exact Server-Side Recipients | Channels | `action_route` |
| :---: | :--- | :--- | :---: | :--- | :--- | :--- | :--- |
| 15 | `DISASTER_MODE_ACTIVATED` | `SYSTEM` | **CRITICAL** | `POST /api/disaster/activate` | All enabled users (`users.enabled = TRUE`) | `IN_APP`, `WEBSOCKET` (`/topic/disaster` + user topic), `FCM` (topic/batch for active responders & staff) | `/disaster` |
| 16 | `DISASTER_MODE_DEACTIVATED` | `SYSTEM` | **NORMAL** | `POST /api/disaster/deactivate` | All enabled users (`users.enabled = TRUE`) | `IN_APP`, `WEBSOCKET` (`/topic/disaster`) | `/disaster` |

### 2.3 Blood Donation & Blood Bank System (4 Events)

| # | `event_type` | `notifications.type` | Priority | Trigger Condition | Exact Server-Side Recipients | Channels | `action_route` |
| :---: | :--- | :--- | :---: | :--- | :--- | :--- | :--- |
| 17 | `BLOOD_REQUEST_CREATED` | `BLOOD_REQUEST_CREATED` | **HIGH** *(CRITICAL if urgency IN ('CRITICAL','STAT'))* | Citizen/Hospital/EMS submits `POST /api/blood-requests` | 1. Target `BLOOD_BANK_STAFF` (or all verified blood banks if `bloodBankId` null)<br>2. Available, opted-in `blood_donor_profiles` with preliminary compatible ABO/Rh group (`blood_donation_alerts_enabled = TRUE`) | `IN_APP`, `WEBSOCKET`, `FCM` | `/portals/blood-bank?request={id}` / `/healthcare/blood/requests/{id}` |
| 18 | `BLOOD_DONATION_OFFERED` | `BLOOD_DONATION_OFFERED` | **NORMAL** | Citizen submits `POST /api/blood-donation-offers` | Target `BLOOD_BANK_STAFF` (or nearby blood bank staff) | `IN_APP`, `WEBSOCKET` | `/portals/blood-bank?offer={id}` |
| 19 | `BLOOD_REQUEST_UPDATED` | `BLOOD_REQUEST_UPDATED` | **HIGH** | Blood bank updates request status (`APPROVED`/`PARTIAL`/`FULFILLED`/`REJECTED`) | Request owner (`requester_id`) | `IN_APP`, `WEBSOCKET`, `FCM` | `/healthcare/blood/requests/{id}` |
| 20 | `BLOOD_DONATION_CONFIRMED` | `BLOOD_DONATION_CONFIRMED` | **NORMAL** | Blood bank schedules or completes donor appointment (`PATCH /api/blood-donation-offers/{id}/status`) | Donor user (`donor_user_id`) | `IN_APP`, `WEBSOCKET`, `FCM` | `/healthcare/blood/offers/{id}` |

### 2.4 Pharmacy, Medicine Orders & Safe Medicine Donations (5 Events)

| # | `event_type` | `notifications.type` | Priority | Trigger Condition | Exact Server-Side Recipients | Channels | `action_route` |
| :---: | :--- | :--- | :---: | :--- | :--- | :--- | :--- |
| 21 | `MEDICINE_ORDER_CREATED` | `MEDICINE_ORDER_CREATED` | **NORMAL** | Citizen places order (`POST /api/pharmacies/orders`) | Owning `PHARMACIST` staff of `pharmacy_id` | `IN_APP`, `WEBSOCKET`, `FCM` | `/portals/pharmacy?order={id}` |
| 22 | `MEDICINE_ORDER_UPDATED` | `MEDICINE_ORDER_UPDATED` | **NORMAL** | Pharmacist verifies Rx, dispatches, completes, or rejects order; or delivery telemetry changes | Order owner (`medicine_orders.user_id`) | `IN_APP`, `WEBSOCKET`, `FCM` | `/healthcare/pharmacy/orders/{id}` |
| 23 | `MEDICINE_DONATION_OFFERED` | `MEDICINE_DONATION_OFFERED` | **NORMAL** | Citizen submits medicine donation to a verified pharmacy (`POST /api/medicine-donations`) | Owning `PHARMACIST` staff of `pharmacy_id` | `IN_APP`, `WEBSOCKET` | `/portals/pharmacy?donation={id}` |
| 24 | `MEDICINE_DONATION_REVIEWED` | `MEDICINE_DONATION_REVIEWED` | **NORMAL** | Pharmacist inspects & approves/rejects donation (`PATCH /api/medicine-donations/{id}/review`) | Donor (`donor_user_id`) | `IN_APP`, `WEBSOCKET`, `FCM` | `/healthcare/pharmacy/donations/{id}` |
| 25 | `MEDICINE_ASSISTANCE_UPDATED` | `MEDICINE_ASSISTANCE_UPDATED` | **NORMAL** | Pharmacist allocates donated medicine or updates assistance request status | Beneficiary (`beneficiary_user_id`) + original donor (anonymized fulfillment notice only, zero beneficiary identity) | `IN_APP`, `WEBSOCKET`, `FCM` | `/healthcare/pharmacy/assistance/{id}` |

### 2.5 Laboratory Workflows (3 Events)

| # | `event_type` | `notifications.type` | Priority | Trigger Condition | Exact Server-Side Recipients | Channels | `action_route` |
| :---: | :--- | :--- | :---: | :--- | :--- | :--- | :--- |
| 26 | `LAB_APPOINTMENT_CREATED` | `LAB_APPOINTMENT_CREATED` | **NORMAL** | Patient books lab test (`POST /api/lab-appointments`) | Owning `LAB_STAFF` of `laboratory_id` | `IN_APP`, `WEBSOCKET` | `/portals/laboratory?appointment={id}` |
| 27 | `LAB_APPOINTMENT_UPDATED` | `LAB_APPOINTMENT_UPDATED` | **NORMAL** | Lab staff updates appointment (`CONFIRMED`/`SAMPLE_COLLECTED`/`IN_PROGRESS`/`CANCELLED`) | Patient (`lab_appointments.user_id`) | `IN_APP`, `WEBSOCKET`, `FCM` | `/healthcare/labs/appointments/{id}` |
| 28 | `LAB_RESULT_AVAILABLE` | `LAB_RESULT_AVAILABLE` | **HIGH** | Lab staff/Doctor publishes result (`PUT /api/lab-appointments/{id}/result`) | Patient (`lab_appointments.user_id`) | `IN_APP`, `WEBSOCKET`, `FCM` *(no values in push)* | `/healthcare/labs/appointments/{id}` |

### 2.6 Doctor / Medical Provider Workflows (2 Events)

| # | `event_type` | `notifications.type` | Priority | Trigger Condition | Exact Server-Side Recipients | Channels | `action_route` |
| :---: | :--- | :--- | :---: | :--- | :--- | :--- | :--- |
| 29 | `PROVIDER_APPOINTMENT_CREATED` | `PROVIDER_APPOINTMENT_CREATED` | **NORMAL** | Patient books consultation (`POST /api/provider-appointments`) | Owning `DOCTOR` (`medical_providers.owner_user_id`) | `IN_APP`, `WEBSOCKET`, `FCM` | `/portals/doctor?appointment={id}` |
| 30 | `PROVIDER_APPOINTMENT_UPDATED` | `PROVIDER_APPOINTMENT_UPDATED` | **NORMAL** | Doctor confirms/completes/cancels OR patient cancels | Counterparty (Patient if actor=Doctor; Doctor if actor=Patient) | `IN_APP`, `WEBSOCKET`, `FCM` | `/healthcare/providers/appointments/{id}` |

---

## 3. Deduplication, Delivery Ledger & Retry Backoff Policy

1. **Idempotent Event Key Construction:**
   - Every event constructs a deterministic key: `<eventType>:<aggregateId>:<stateTokenOrMinuteBucket>`.
   - Examples:
     - `SOS_CREATED:550e8400-...:v1`
     - `INCIDENT_STATUS_CHANGED:550e8400-...:AT_HOSPITAL`
     - `LAB_RESULT_AVAILABLE:9911aa22-...:v1`
   - `notification_events.event_key` (`UNIQUE`) + `uq_notifications_user_event_key` guarantee that retries or concurrent workers cannot insert duplicate notifications for the same user and event.
2. **Delivery Ledger & Exponential Backoff:**
   - For each recipient and eligible channel (`IN_APP`, `WEBSOCKET`, `FCM`), an entry is recorded in `notification_deliveries`.
   - `IN_APP` is marked `DELIVERED` immediately on transaction commit.
   - `WEBSOCKET` is attempted immediately `afterCommit`; if no active STOMP session exists for `userId`, recorded as `SKIPPED_OFFLINE` (while `IN_APP` persists for reconnect fetch).
   - `FCM` checks `user_push_tokens(active = TRUE)` and `user_notification_preferences`:
     - If no token registered -> `SKIPPED_NO_TOKEN`.
     - If user disabled category or non-critical quiet hours apply -> `SKIPPED_PREFERENCE` (`CRITICAL` emergency alerts ignore quiet hours).
     - On transient FCM failure (`5xx`, timeout, `UNAVAILABLE`): `status = RETRYING`, `attempt_count++`, scheduled via exponential backoff:
       - Attempt 1: `+15s`
       - Attempt 2: `+60s`
       - Attempt 3: `+5m`
       - Attempt 4: `+15m`
       - Attempt 5: `+60m` -> after 5 failures, `status = FAILED`.
     - On permanent FCM `UNREGISTERED` / `INVALID_ARGUMENT`: deactivate token (`user_push_tokens.active = FALSE`) and mark delivery `FAILED`.
3. **FCM Credential Guard (`<original_task>` §8):**
   - If `FCM_CREDENTIALS_PATH` / Firebase Admin SDK is not configured on the host, Spring Boot injects a clearly labeled **`SandboxFcmPushAdapter`** (`LOCAL_SANDBOX` mode) which logs delivery attempts and records `SKIPPED_NO_TOKEN` (when no token is registered) or `FAILED` with `last_error = 'SANDBOX_MODE_NO_FCM_CREDENTIALS'` and `provider_message_id = 'SANDBOX_LOGGED'` (when a token is registered in sandbox mode) without ever falsely claiming live device push delivery.

---

## 4. Android Notification Channels, Sound & Vibration Settings

| Channel ID | Importance | Target Events | Sound & Vibration | Bypass DND / Behavior |
| :--- | :---: | :--- | :--- | :--- |
| `smartaid_emergency_critical` | `MAX` / `HIGH` | `SOS_CREATED`, `VOLUNTEER_MATCHED`, `HANDOVER_CREATED`, `DISASTER_MODE_ACTIVATED` | Custom alert tone (when `emergency_sound_enabled = true`) + strong vibration pattern `[0, 400, 200, 400, 200, 600]` (when `emergency_vibration_enabled = true`) | Heads-up banner, lockscreen public visibility (`VISIBILITY_PUBLIC` safe because payload has zero PHI) |
| `smartaid_care_updates` | `DEFAULT` / `HIGH` | Incident updates, Blood requests/offers, Pharmacy orders, Lab results, Provider appointments | Standard notification sound + short vibration | Opens `actionRoute` on tap |
| `smartaid_system_alerts` | `LOW` / `DEFAULT` | `DISASTER_MODE_DEACTIVATED`, general system notices | Respects device DND / user quiet hours | Silent badge update |
