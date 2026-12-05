# Smart Aid — Unified Notification Routing & Privacy Contract (Reconciled, M0 / R1)

**Implementation Basis:** `V10__unified_notifications_and_healthcare_workflows.sql`, `NotificationOrchestratorService.java`, `NotificationRelayScheduler.java`, `ZeroPhiPushSanitizer.java`, `FcmConfig.java`, `EmergencyNotificationService.java`, and `docs/notification-matrix/NOTIFICATION_ROUTING_MATRIX.md`.  
**Current Wiring Status (2026-12-04):**
- Outbox (`notification_events`), Delivery Ledger (`notification_deliveries`), Retry Scheduler (`15s -> 60s -> 5m -> 15m -> 60m`), Zero-PHI Push Sanitizer, and `NotificationController` (8 endpoints) are **LIVE & UNIT-TESTED** (`P4-01` DONE).
- Events `#1–#12` and `#15–#16` are **WIRED** in `EmergencyNotificationService`.
- Events `#13–#14` (`HANDOVER_CREATED`, `HANDOVER_ACKNOWLEDGED`) are **implemented in `EmergencyNotificationService`**, awaiting wiring in M1 handover service.
- Events `#17–#30` (Blood, Pharmacy, Lab, Provider) are **CONTRACTED BELOW**, awaiting M1 service wiring.

---

## 1. Zero-PHI Push Privacy Rules (`ZeroPhiPushSanitizer`)

1. **Prohibited in Push/Lock-Screen Payloads (`FCM` / `APNs`):**
   - Never include patient name/email/phone (regex-scrubbed by `ZeroPhiPushSanitizer.sanitizeText`), blood type (`medical_profiles`), allergies, medications, diagnosis/triage symptoms, lab result values, prescription drug names, or chief complaints.
   - `ZeroPhiPushSanitizer.safePushBodyForEvent(...)` replaces clinical workflow bodies (`LAB_RESULT_AVAILABLE`, `HANDOVER_CREATED`, `MEDICINE_ORDER_CREATED/UPDATED`, `MEDICINE_ASSISTANCE_UPDATED`, `PROVIDER_APPOINTMENT_CREATED/UPDATED`, `BLOOD_REQUEST_CREATED`) with generic non-PHI summaries + `actionRoute`.
2. **Authenticated Fetch on Open:** Clicking a push/local/in-app notification navigates to `actionRoute` and fetches clinical details strictly over HTTPS + `Authorization: Bearer <jwt>` after server-side RBAC/ownership checks.

---

## 2. Complete 30 Canonical Notification Events Matrix

| # | `event_type` | `notifications.type` | Priority | Trigger Condition | Recipients | Channels | `action_route` | Status |
| :---: | :--- | :--- | :---: | :--- | :--- | :--- | :--- | :---: |
| 1 | `SOS_CREATED` | `EMERGENCY_ALERT` | **CRITICAL** | `POST /api/incidents` | Reporter + all `EMS` & `ADMIN` | `IN_APP`, `WEBSOCKET` (`/topic/ecc/incidents` + user), `FCM` | `/emergencies/{id}` / `/ecc?incident={id}` | **Wired** |
| 2 | `SOS_UPDATED` | `STATUS_CHANGED` | **HIGH** | Disaster triage tag updated | Reporter + assigned responders + `EMS` | `IN_APP`, `WEBSOCKET` | `/emergencies/{id}` | **Wired** |
| 3 | `SOS_CANCELLED` | `STATUS_CHANGED` | **HIGH** | Incident cancelled | Reporter (if != actor) + responders + hospital/doctor + `EMS` | `IN_APP`, `WEBSOCKET`, `FCM` | `/emergencies/{id}` | **Wired** |
| 4 | `VOLUNTEER_MATCHED` | `EMERGENCY_ALERT` | **CRITICAL** | Eligible nearby volunteers within `maximumRadiusKm` | Skill+cert+available+verified nearby `VOLUNTEER`s | `IN_APP`, `WEBSOCKET`, `FCM` | `/volunteer/nearby` | **Wired** |
| 5 | `VOLUNTEER_ACCEPTED` | `INCIDENT_ACCEPTED` | **HIGH** | Volunteer accepts OR EMS `assign-responders` | Reporter + `EMS` + assigned volunteer(s) | `IN_APP`, `WEBSOCKET`, `FCM` | `/emergencies/{id}` | **Wired** |
| 6 | `VOLUNTEER_ARRIVED` | `RESPONDER_ASSIGNED` | **HIGH** | Mission updated to `ARRIVED` | Reporter + `EMS` + co-responders | `IN_APP`, `WEBSOCKET`, `FCM` | `/emergencies/{id}` | **Wired** |
| 7 | `VOLUNTEER_COMPLETED` | `STATUS_CHANGED` | **NORMAL** | Mission updated to `COMPLETED`/`CANCELLED` | Reporter + `EMS` | `IN_APP`, `WEBSOCKET` | `/emergencies/{id}` | **Wired** |
| 8 | `EMS_ASSIGNED` | `EMS_ASSIGNED` | **HIGH** | `POST /api/ems/incidents/{id}/assign` | Reporter + assigned volunteers | `IN_APP`, `WEBSOCKET`, `FCM` | `/emergencies/{id}` | **Wired** |
| 9 | `AMBULANCE_ASSIGNED` | `AMBULANCE_ASSIGNED` | **HIGH** | `POST /api/ems/incidents/{id}/assign-ambulance` | Reporter + volunteers + `EMS` + assigned `HOSPITAL` | `IN_APP`, `WEBSOCKET`, `FCM` | `/emergencies/{id}` | **Wired** |
| 10 | `HOSPITAL_ASSIGNED` | `HOSPITAL_RECOMMENDED` | **HIGH** | `POST /api/ems/incidents/{id}/select-hospital` | Linked `HOSPITAL` staff + Reporter + responders | `IN_APP`, `WEBSOCKET`, `FCM` | `/portals/hospital?incident={id}` / `/emergencies/{id}` | **Wired** |
| 11 | `DOCTOR_ASSIGNED` | `DOCTOR_ASSIGNED` | **HIGH** | `POST /api/ems/incidents/{id}/assign-doctor` | Assigned `DOCTOR` + `EMS` + receiving `HOSPITAL` | `IN_APP`, `WEBSOCKET`, `FCM` | `/portals/doctor?incident={id}` | **Wired** |
| 12 | `INCIDENT_STATUS_CHANGED` | `STATUS_CHANGED` | **HIGH** | Incident transitions or hospital case ack | Reporter (if != actor) + responders + hospital + doctor + `EMS` | `IN_APP`, `WEBSOCKET`, `FCM` | `/emergencies/{id}` | **Wired** |
| 13 | `HANDOVER_CREATED` | `HANDOVER_CREATED` | **CRITICAL** | `POST /api/handovers` | Receiving `HOSPITAL` staff + assigned `DOCTOR` | `IN_APP`, `WEBSOCKET`, `FCM` | `/portals/hospital?handover={id}` | **M1 Wire** |
| 14 | `HANDOVER_ACKNOWLEDGED` | `HANDOVER_ACKNOWLEDGED` | **NORMAL** | `POST /api/handovers/{id}/acknowledge` | Submitting `EMS` + `EMS` coordinators | `IN_APP`, `WEBSOCKET` | `/ecc?incident={incidentId}` | **M1 Wire** |
| 15 | `DISASTER_MODE_ACTIVATED` | `SYSTEM` | **CRITICAL** | `POST /api/disaster/activate` | All enabled users (`users.enabled = TRUE`) | `IN_APP`, `WEBSOCKET` (`/topic/disaster`), `FCM` | `/disaster` | **Wired** |
| 16 | `DISASTER_MODE_DEACTIVATED` | `SYSTEM` | **NORMAL** | `POST /api/disaster/deactivate` | All enabled users (`users.enabled = TRUE`) | `IN_APP`, `WEBSOCKET` (`/topic/disaster`) | `/disaster` | **Wired** |
| 17 | `BLOOD_REQUEST_CREATED` | `BLOOD_REQUEST_CREATED` | **HIGH** *(CRITICAL if `CRITICAL`/`STAT`)* | `POST /api/blood-requests` | Target `BLOOD_BANK_STAFF` + compatible available opted-in `blood_donor_profiles` | `IN_APP`, `WEBSOCKET`, `FCM` | `/portals/blood-bank?request={id}` / `/healthcare/blood/requests/{id}` | **M1** |
| 18 | `BLOOD_DONATION_OFFERED` | `BLOOD_DONATION_OFFERED` | **NORMAL** | `POST /api/blood-donation-offers` | Target `BLOOD_BANK_STAFF` | `IN_APP`, `WEBSOCKET` | `/portals/blood-bank?offer={id}` | **M1** |
| 19 | `BLOOD_REQUEST_UPDATED` | `BLOOD_REQUEST_UPDATED` | **HIGH** | `PATCH /api/blood-requests/{id}/status` | Request owner (`requester_id`) | `IN_APP`, `WEBSOCKET`, `FCM` | `/healthcare/blood/requests/{id}` | **M1** |
| 20 | `BLOOD_DONATION_CONFIRMED` | `BLOOD_DONATION_CONFIRMED` | **NORMAL** | `PATCH /api/blood-donation-offers/{id}/status` | Donor (`donor_user_id`) | `IN_APP`, `WEBSOCKET`, `FCM` | `/healthcare/blood/offers/{id}` | **M1** |
| 21 | `MEDICINE_ORDER_CREATED` | `MEDICINE_ORDER_CREATED` | **NORMAL** | `POST /api/pharmacies/orders` | Owning `PHARMACIST` of `pharmacy_id` | `IN_APP`, `WEBSOCKET`, `FCM` | `/portals/pharmacy?order={id}` | **M1** |
| 22 | `MEDICINE_ORDER_UPDATED` | `MEDICINE_ORDER_UPDATED` | **NORMAL** | Rx verified / order status / delivery telemetry | Order owner (`medicine_orders.user_id`) | `IN_APP`, `WEBSOCKET`, `FCM` | `/healthcare/pharmacy/orders/{id}` | **M1** |
| 23 | `MEDICINE_DONATION_OFFERED` | `MEDICINE_DONATION_OFFERED` | **NORMAL** | `POST /api/medicine-donations` | Owning `PHARMACIST` of `pharmacy_id` | `IN_APP`, `WEBSOCKET` | `/portals/pharmacy?donation={id}` | **M1** |
| 24 | `MEDICINE_DONATION_REVIEWED` | `MEDICINE_DONATION_REVIEWED` | **NORMAL** | `PATCH /api/medicine-donations/{id}/review` | Donor (`donor_user_id`) | `IN_APP`, `WEBSOCKET`, `FCM` | `/healthcare/pharmacy/donations/{id}` | **M1** |
| 25 | `MEDICINE_ASSISTANCE_UPDATED` | `MEDICINE_ASSISTANCE_UPDATED` | **NORMAL** | `PATCH /api/medicine-assistance-requests/{id}/allocate` | Beneficiary (`beneficiary_user_id`) + anonymized donor notice | `IN_APP`, `WEBSOCKET`, `FCM` | `/healthcare/pharmacy/assistance/{id}` | **M1** |
| 26 | `LAB_APPOINTMENT_CREATED` | `LAB_APPOINTMENT_CREATED` | **NORMAL** | `POST /api/lab-appointments` | Owning `LAB_STAFF` of `laboratory_id` | `IN_APP`, `WEBSOCKET` | `/portals/laboratory?appointment={id}` | **M1** |
| 27 | `LAB_APPOINTMENT_UPDATED` | `LAB_APPOINTMENT_UPDATED` | **NORMAL** | `PATCH /api/lab-appointments/{id}/status` | Patient (`lab_appointments.user_id`) | `IN_APP`, `WEBSOCKET`, `FCM` | `/healthcare/labs/appointments/{id}` | **M1** |
| 28 | `LAB_RESULT_AVAILABLE` | `LAB_RESULT_AVAILABLE` | **HIGH** | `PUT /result` or `POST /result-file` | Patient (`lab_appointments.user_id`) | `IN_APP`, `WEBSOCKET`, `FCM` *(Zero-PHI)* | `/healthcare/labs/appointments/{id}` | **M1** |
| 29 | `PROVIDER_APPOINTMENT_CREATED` | `PROVIDER_APPOINTMENT_CREATED` | **NORMAL** | `POST /api/provider-appointments` | Owning `DOCTOR` (`medical_providers.owner_user_id`) | `IN_APP`, `WEBSOCKET`, `FCM` | `/portals/doctor?appointment={id}` | **M1** |
| 30 | `PROVIDER_APPOINTMENT_UPDATED` | `PROVIDER_APPOINTMENT_UPDATED` | **NORMAL** | Status change or patient cancel | Counterparty (Patient or Doctor) | `IN_APP`, `WEBSOCKET`, `FCM` | `/healthcare/providers/appointments/{id}` | **M1** |

---

## 3. Outbox, Retry Backoff, FCM Sandbox & Android Channels

1. **Deduplication & After-Commit:** `notification_events.event_key` (`UNIQUE`) + `uq_notifications_user_event_key` guarantee zero duplicates. `NotificationOrchestratorService` writes `notification_events`, `notifications`, and `notification_deliveries` in-transaction and triggers `NotificationDispatchExecutor` strictly `afterCommit`.
2. **Delivery Ledger & Backoff:**
   - `IN_APP`: `DELIVERED` at commit.
   - `WEBSOCKET`: `DELIVERED` if active STOMP session exists, else `SKIPPED_OFFLINE` (persisted `IN_APP` supports reconnect REST resync).
   - `FCM`: `SKIPPED_NO_TOKEN`, `SKIPPED_PREFERENCE` (`CRITICAL` emergency alerts bypass quiet hours), or `RETRYING` (`+15s -> +60s -> +5m -> +15m -> +60m`, max 5 attempts -> `FAILED`; permanent `UNREGISTERED`/`INVALID_ARGUMENT` deactivates token).
   - **Credential Guard (`FcmConfig`):** Without `FCM_CREDENTIALS_PATH`, `SandboxFcmPushAdapter` (`LOCAL_SANDBOX`) logs attempts without falsely claiming live push delivery.
3. **Android Notification Channels (`ZeroPhiPushSanitizer.resolveAndroidChannel`):**
   - `smartaid_emergency_critical` (`CRITICAL`, `SOS_CREATED`, `VOLUNTEER_MATCHED`, `HANDOVER_CREATED`, `DISASTER_MODE_ACTIVATED`) — configurable sound + strong vibration.
   - `smartaid_care_updates` (incident updates, blood, pharmacy, lab, provider) — standard alert + `actionRoute` open.
   - `smartaid_system_alerts` (`LOW` priority, `DISASTER_MODE_DEACTIVATED`, `SYSTEM`) — quiet-hours aware.
