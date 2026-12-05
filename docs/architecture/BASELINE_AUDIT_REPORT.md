# Smart Aid — Phase 0 / Phase 1 Baseline Audit Report

**Audit Date:** 2026-12-03  
**Repository:** `d:\hamo\Projects\SmartAid`  
**Git Branch / Commit:** `recovery/laptop-primary-2026-12-02` at `ff81f00` (`chore: checkpoint laptop work before GitHub integration`) + uncommitted staged merge changes (`All conflicts fixed but you are still merging`)  
**Principal Architect Framing (`AGENTS.md` Rule #1):** Smart Aid is strictly a safety-aware research and coordination software prototype. It is **not** a certified medical device, diagnostic engine, or replacement for official emergency numbers (`123` / `911`).

---

## Executive Baseline Snapshot & Observed Verification Results

| Layer | Command / Inspection Executed | Observed Result | Key Architectural Notes |
| :--- | :--- | :--- | :--- |
| **PostgreSQL 18 + PostGIS** | Live inspection (`scripts/view-database.ps1` + `psql` status/column audit on `127.0.0.1:5432/smartaid`) | **LIVE & POPULATED** (`47` tables in `public` = `45` app tables + `flyway_schema_history` + `spatial_ref_sys`; `users`: `214`, `incidents`: `108`, `notifications`: `2,186`, `ambulance_tracking`: `0`, `hospital_partner_requests`: `2 PENDING`) | Flyway `V1`–`V9__map_disaster_persistence_and_spatial_alignment.sql` applied cleanly. Live `medicine_orders.order_status` includes `DISPENSED` (3 rows) and `blood_requests.status` includes `ALLOCATED` (4) / `DISPATCHED` (3) — V10 CHECKs must preserve them. **Blocker:** Staged `V9__notification_unread_index.sql` duplicates version `V9`. |
| **Spring Boot 3.5.7 Backend** | `backend\mvnw.cmd test` | **65 run: 58 passed, 7 errors** in `SecurityRbacWebMvcTest` | All 7 errors stem from staged `JwtAuthenticationFilter` injecting `UserAccountRepository` without `@MockitoBean UserAccountRepository` in `SecurityRbacWebMvcTest`. All 24 controllers (`121` REST endpoints) compile cleanly. Tests use mocks (no Testcontainers/live PostgreSQL integration tests). |
| **Angular 21 Web Dashboard** | `npx ng test --watch=false` | **5 spec files, 22 passed** | Standalone Angular 21.2 SPA; monolithic `App` component (`app.ts` 808 lines, `app.html` 1,233 lines), custom dark SVG map (no street tiles), `5s` 23-call HTTP polling, zero WebSocket/STOMP, zero notification inbox UI. |
| **Flutter Mobile App** | `dart analyze --suppress-analytics` & `flutter test --no-pub` (with `no_proxy='127.0.0.1,localhost'`) | `dart analyze`: **No issues found!**; `flutter test --no-pub`: **97 passed across all 16 Dart test files** | Windows sandbox sets lowercase `http_proxy`/`https_proxy` (`127.0.0.1:55911`); without `no_proxy='127.0.0.1,localhost'` + `--no-pub`, loopback `flutter_tester` WebSocket upgrade returns `HTTP 403` and unflagged `dart analyze` stalls. Uses `google_maps_flutter: ^2.10.0`, Riverpod, Dio, `stomp_dart_client`. Missing FCM (`firebase_messaging`) and local notification/alarm packages (`flutter_local_notifications`). |
| **Android Hardware / Emulator** | `adb.exe devices` | **0 connected devices or emulators** | Root APKs `SmartAid-V1.apk` (must remain untouched) and `SmartAid-V2.apk` exist via Git LFS. |

> [!WARNING]
> **Documentation Reconciliation Finding:** Pre-existing files under `docs/implementation/*` (`BASELINE_AUDIT.md`, `FEATURE_MATRIX.md`, `KNOWN_ISSUES.md`, `contracts/*`), `docs/CODE_AUDIT.md`, `docs/TECHNICAL_CONTRACTS.md`, and `docs/API_ENDPOINTS_GENERATED.md` were merged/staged from an earlier branch (`main` at `17eb39a` + PR #26 patch). They still claim `44` tables, `117` endpoints, and "in-memory disaster mode" / "no `MapController`", contradicting the actual `ff81f00` codebase which already contains `V9__map_disaster_persistence_and_spatial_alignment.sql` (`45` app tables), `DisasterModeState`, `MapController` (`GET /api/map/feed`), `AnalyticsController.sandboxStatus`, `HospitalController.getHospital`, and `EmsController.assignResponders` (`121` endpoints total). This report and its companion Phase 1 contracts reflect **direct source-code verification** of the live workspace.

---

## 1. Fully Implemented Features

Features where UI (Mobile and/or Web), REST API, Spring Boot business logic, PostgreSQL persistence, and automated unit/widget tests exist and are wired end-to-end:

1. **Authentication & Rotating Refresh Token Lifecycle**
   - **Backend:** `backend/src/main/java/com/smartaid/platform/auth/AuthController.java`, `AuthService.java`, `UserController.java`, `security/JwtService.java`, `security/SecurityConfig.java` (`BCryptPasswordEncoder(12)`, SHA-256 hashed rotating `refresh_tokens`, `USER`/`VOLUNTEER`/`HOSPITAL` registration paths).
   - **Clients:** `mobile/lib/features/auth/` (`login_page.dart`, `auth_controller.dart`, `auth_repository.dart`, `token_store.dart`), `web-dashboard/src/app/core/auth.service.ts`.
   - **DB:** `users`, `roles`, `user_roles`, `refresh_tokens`, `hospital_partner_requests` (`V1`, `V6`, `V8` — all 9 seeded roles).
2. **Manual SOS Creation with Advisory-Lock Idempotency & Deterministic Triage**
   - **Backend:** `incident/IncidentController.java` (`POST /api/incidents`, `GET /api/incidents/mine`, `GET /api/incidents/my`, `GET /api/incidents/{id}`, `PATCH/POST /api/incidents/{id}/status`), `IncidentService.java`, `IncidentRequestFingerprint.java`, `IncidentIdempotencyKeyRepository.java` (`pg_advisory_xact_lock`), `triage/TriageService.java`.
   - **DB:** `incidents`, `emergency_types`, `incident_status_history`, `triage_assessments`, `incident_idempotency_keys` (`V1`, `V2`, `V7`).
   - **Note:** Backend + offline sync queue support `emergencyType` and `notes`, though online Flutter confirmation flow currently restricts fields (see §6).
3. **Volunteer Onboarding, Availability, Location & Single-Mission Lifecycle**
   - **Backend:** `volunteer/VolunteerController.java`, `VolunteerService.java`, `MissionStatus.java` (`ACCEPTED -> ARRIVED -> COMPLETED/CANCELLED`), `SmartDispatchController.java`, `SmartDispatchService.java`.
   - **Mobile:** `mobile/lib/features/volunteer/` (`volunteer_dashboard_page.dart`, `nearby_incidents_page.dart`, `volunteer_telemetry_controller.dart`).
   - **DB:** `volunteer_profiles`, `skills`, `volunteer_skills`, `certifications`, `volunteer_certifications`, `emergency_responses` (`V1`, `V3`, `V8`).
4. **Multi-Responder Coordination (Up to 3 Responders with Deadlock-Free Locking)**
   - **Backend:** `ems/EmsController.java` (`/assign`, `/assign-responders`), `EmsService.java` (UUID-sorted `PESSIMISTIC_WRITE` on `Incident -> VolunteerProfile`).
   - **Clients:** Web `web-dashboard/src/app/components/responder-dispatch/responder-dispatch-panel.component.*`, Mobile `mobile/lib/features/ems/ems_dashboard_page.dart` (`_MultiResponderDispatchSheet`), Citizen `mobile/lib/features/emergency/active_emergency_page.dart`.
5. **Smart ER Multi-Criteria Hospital Scoring & Hospital Congestion Updates**
   - **Backend:** `smarter/HospitalController.java`, `HospitalService.java`, `SmartErController.java`, `SmartErService.java` (`0.30` travel / `0.30` capability / `0.25` specialty / `0.15` congestion).
   - **Clients:** Mobile `mobile/lib/features/ems/smart_er_page.dart`, `mobile/lib/features/healthcare/organization_portal_page.dart`, Web `hospitals` tab in `web-dashboard/src/app/app.html` (`dirtyCongestionIds` protection).
   - **DB:** `hospitals`, `hospital_specialties`, `hospital_resources` (`V1`, `V5`).
6. **Persistent Disaster Mode State & START Triage Tagging (Backend + Mobile)**
   - **Backend:** `disaster/DisasterController.java`, `DisasterService.java`, `DisasterModeState.java`, `V9__map_disaster_persistence_and_spatial_alignment.sql`.
   - **Mobile:** `mobile/lib/features/disaster/` (`disaster_management_page.dart`, `disaster_controller.dart`, `disaster_repository.dart`). *(Missing on Web; see §5).*
7. **AED & First-Aid Equipment Directory + PostGIS Spatial Nearby Query**
   - **Backend:** `resource/AedController.java`, `AedDeviceRepository.java` (`ST_DWithin` native PostGIS query).
   - **Mobile:** `mobile/lib/features/resources/nearby_resources_page.dart`, `LiveMapPage`.
8. **Medical Profile & Emergency Contacts (Citizen Self-Service)**
   - **Backend:** `profile/ProfileController.java`, `ProfileService.java`.
   - **Mobile:** `mobile/lib/features/profile/` (`medical_profile_page.dart`, `emergency_contacts_page.dart`, `user_profile_page.dart`).
9. **Smart Training Academy (Courses, Lessons, Quiz & Volunteer Certification Sync)**
   - **Backend:** `training/TrainingController.java`, `TrainingService.java`, `VolunteerCertificationRepository.java` (`syncFromPassedTraining`).
   - **Mobile:** `mobile/lib/features/training/` (`training_courses_page.dart`, `course_detail_page.dart`, `certificate_dialog.dart`).
10. **Emergency Risk Analytics, Smart ER Research Benchmark & R5 Sandbox Adapter Transparency**
    - **Backend:** `analytics/AnalyticsController.java`, `AnalyticsService.java`, `common/SandboxAdapterStatus.java`.
    - **Clients:** Web `analytics` tab, Mobile `mobile/lib/features/analytics/analytics_page.dart`.
11. **Offline Emergency Mode & Idempotent Local SOS Draft Sync**
    - **Mobile:** `mobile/lib/features/offline/offline_emergency_page.dart`, `offline_emergency_service.dart` (cached EN/AR CPR/bleeding/choking guides, local queue with explicit "responders NOT alerted until synced" notice, `Idempotency-Key` sync).
12. **Admin Audit Logging & Volunteer Verification**
    - **Backend:** `audit/AuditService.java`, `admin/AdminController.java`, `AdminService.java`.
    - **Clients:** Mobile `admin_audit_logs_page.dart`, `admin_volunteers_page.dart`, `admin_users_page.dart`; Web `admin` tab.

---

## 2. Partially Implemented Features

Features with working layers that lack critical product, safety, or cross-tier completeness:

1. **Unified Real-Time & Push Notification Architecture**
   - **What works:** `notifications` table (`V1`), `NotificationController` (`GET /api/notifications`, `PATCH /api/notifications/{id}/read`), staged `NotificationService.broadcast()` + `unreadCount()` + `STATUS_CHANGED` on external transition; STOMP `/ws` for `/topic/incidents/{incidentId}` (with after-commit hook in staged `IncidentService.java`) consumed by Flutter `ActiveEmergencyPage`.
   - **What is missing:**
     - Only `EMERGENCY_ALERT`, `STATUS_CHANGED` (staged), and `SYSTEM` (disaster broadcast) are emitted; `RESPONDER_ASSIGNED`, `INCIDENT_ACCEPTED`, `AMBULANCE_ASSIGNED`, `HOSPITAL_RECOMMENDED` enums exist unused, and **zero** notifications exist for Blood Bank, Pharmacy, Delivery, Lab, Doctor, or Handover events.
     - No transactional outbox (`notification_events`), no delivery tracking/retries (`notification_deliveries`), no deduplication `event_key`, no FCM/push token table/adapter, no user notification preferences.
     - WebSocket `/ws` has **no** `/topic/users/{userId}/notifications` or `/topic/ecc/incidents` topics, and `WebSocketConfig`/`WebSocketAuthorizationInterceptor` only authorize `/topic/incidents/{id}`.
     - Flutter `NotificationsRepository` discards `title` and `body` from backend JSON and lacks FCM, local notifications, alarm sound/vibration, unread badge, mark-all-read, and click-to-open navigation.
     - Angular Dashboard has **0% WebSocket/STOMP** and **0% Notification Bell/Inbox** (uses 5s polling of 10–23 endpoints instead).
2. **Street-Level Maps, Navigation & Route Polylines**
   - **What works:** Backend `GET /api/map/feed` (`MapService.java`) enforces role-scoped markers for Incidents, Responders, Hospitals, AEDs, and Ambulances; Flutter `LiveMapPage` + `SmartAidMapView` render `google_maps_flutter` with those 5 layers.
   - **What is missing:**
     - **Angular `SpatialMapComponent`** is a custom dark `<svg viewBox="0 0 900 560">` coordinate grid with an 8-point stylized Nile polyline — **zero street tiles (Leaflet/MapLibre + OSM), zero street/road names, zero neighborhood details**.
     - Both Backend `MapFeedResponse` and both clients lack markers for **Pharmacies, Laboratories, Blood Banks, and Medical Providers/Doctors**, even though PostGIS `GEOGRAPHY(POINT, 4326)` columns and triggers were already added in `V9`.
     - Zero route polylines (`Ambulance/Responder -> Incident -> Hospital`) and zero routing adapter (OSRM or transparent fallback); `SmartDispatchService` / `SmartErService` use straight-line Haversine ETAs only.
     - Angular map has hardcoded English sublabels (`'Active Mission'`, `'Available'`, `'Offline'`) and raw English enum `<select>` options in Arabic mode.
3. **Blood Bank & Blood Donation Workflows**
   - **What works:** Verified blood bank directory, `blood_inventory` read/update (`PUT /api/blood-banks/{bankId}/inventory/{bloodGroup}`), citizen `POST /api/blood-requests`, and basic `PENDING -> FULFILLED` status update.
   - **What is missing:** No citizen blood donor registration (`blood_donor_profiles`), no donor availability toggle, no blood donation offer workflow (`blood_donation_offers`), no donor appointment scheduling, no preliminary compatibility matching, no inventory decrement/credit transaction on fulfillment/donation, no request status machine (`APPROVED`/`PARTIAL`/`REJECTED`/`CANCELLED`), and no donor/bank notifications. Angular `EccApiService.updateBloodInventory` is dead code never called by the UI.
4. **Pharmacy, Medicine Search, Prescriptions & Medicine Donations**
   - **What works:** Pharmacy directory, `GET /api/medicines` & `/search`, `GET/PUT /api/pharmacies/{id}/inventory`, citizen non-Rx order placement (`placeMedicineOrder` decrements `pharmacy_inventory` and auto-creates a sandbox `MedicalDelivery`), and pharmacist order/delivery status updates.
   - **What is missing:**
     - Citizens in Flutter (`ConnectedHealthcarePage`) cannot search medicines by name/active ingredient, view stock/price/dosage/strength, or choose a specific medicine (mobile auto-picks `.first` non-Rx item).
     - Prescription medicines are blindly blocked (`403 PRESCRIPTION_REQUIRED`) with no prescription upload or pharmacist verification workflow.
     - **Medicine donations & assistance requests (`medicine_donations`, `medicine_assistance_requests`) do not exist** at DB, API, Web, or Mobile layers.
     - Angular `pharmacy` tab ignores `pharmacies` signal, lacks medicine catalog/stock/price editor (`GET /medicines`, `PUT /inventory`), omits ordered medicine name in the orders table, and cannot manually create deliveries (`POST /api/medical-deliveries`).
5. **Laboratory Catalog, Home Collection & Results**
   - **What works:** Verified laboratories, `lab_services` creation/listing, booking (`POST /api/lab-appointments`), status update, result text submission (`PUT /api/lab-appointments/{appId}/result`), and JSON report read (`GET /api/lab-appointments/{appId}/report`).
   - **What is missing:** Preparation instructions, service availability flag, home-collection flag/address, structured result metrics / file upload, patient result-viewing UI in Flutter (`getMyLabAppointments` and `/report` are absent from `HealthcareRepository`), and patient notifications. Mobile `bookFirstLabService` blindly books `svcs.first`. Angular `publishLabResult()` submits a hardcoded string (`'Verified Panel Complete — Within Reference Range'`) with zero user input (critical clinical-safety UX defect).
6. **Doctor & Hospital Workflows**
   - **What works:** Hospital capacity update (`PATCH /api/hospitals/{id}/capacity`), EMS handover creation (`POST /api/handovers`) and acknowledgement (`POST /api/handovers/{id}/acknowledge`), provider directory and appointments (`SCHEDULED -> CONFIRMED` / `CANCELLED`).
   - **What is missing:** Hospital partner onboarding approval flow (Admin cannot approve `hospital_partner_requests` and link a `HOSPITAL` user to their `hospital_id`), hospital ER/ICU bed & capability management UI, hospital incoming en-route case acknowledgement (`HOSPITAL_SELECTED` / `AT_HOSPITAL`), Doctor portal isolation (merged with Labs on Angular), Doctor on-duty/availability toggle, Doctor assigned emergency cases, and Doctor handover notes/consultation history.
7. **Ambulance Fleet Management & Incident Lifecycle Completion**
   - **What works:** `ambulances` + `ambulance_tracking` tables, `AmbulanceController` CRUD/status, `IncidentController` status endpoint.
   - **What is missing:** No `assigned_ambulance_id` / `assigned_hospital_id` / `assigned_doctor_id` on `incidents`; no dedicated EMS endpoints to bind an ambulance or Smart ER hospital to an incident; `ambulance_tracking` history table is never written to by `AmbulanceController.updateStatus`; Angular does not wire `POST /api/ambulances`, `PATCH /api/ambulances/{id}/status`, `PATCH /api/incidents/{id}/status`, or `POST /api/handovers`.
8. **Organization Verification & Admin Governance**
   - **What works:** Volunteer verification (`POST /api/admin/volunteers/{id}/verify`), user enable/disable & role patch APIs, audit logs.
   - **What is missing:** `HospitalPartnerRequest` has no Admin approval endpoint (`APPROVED`/`DECLINED`); `pharmacies`, `blood_banks`, `laboratories`, `medical_providers` lack owner linking (`owner_user_id`) and Admin verification review queues.

---

## 3. Database-Only Features (Schema Exists, Zero or Unused Code Wiring)

| DB Table / Column (Migration) | Current Code Status | Gap |
| :--- | :--- | :--- |
| `ambulance_tracking` (`V1`) | Table + PostGIS trigger exist; **no JPA entity, repository, or writes** in `AmbulanceController` | Updating ambulance location/status does not record GPS breadcrumb history. |
| `system_settings` (`V1`, `V2`) | Seeded with `smart_dispatch.weights` and `smart_er.weights`, **never read by services** | `SmartDispatchService` hardcodes `0.45/0.25/0.20/0.10`; `SmartErService` reads `application.yml` (`SmartErProperties`) instead of DB weights. |
| `audit_logs.metadata` (`V1` JSONB) | Column exists, `AuditLog` / `AuditService.record(..., Map metadata)` **ignores the `metadata` parameter completely** (lines 14–16 of `AuditService.java`) | Structured audit metadata passed by `AdminService`, `DisasterService`, `EmsService` is silently dropped! |
| `emergency_responses.ambulance_id` (`V1`) | Column exists in DB (`UUID REFERENCES ambulances(id)`), **absent from `EmergencyResponse.java` JPA entity** | Multi-responder entity models volunteers only; ambulances cannot be attached to `emergency_responses` or `incidents`. |
| `hospital_partner_requests` (`V6`) `APPROVED`/`DECLINED` | Only inserted on registration (`PENDING`) and read via `GET /api/hospital-partner/me` | Zero Admin endpoints or services transition `status` to `APPROVED`/`DECLINED` or link a verified `Hospital`. |
| `medicines.strength` *(missing)* & `pharmacy_inventory` | `medicines` has `active_ingredient` and `dosage_form`, no `strength`; `pharmacy_inventory` is read/written on backend but unused on Angular | Needs additive column `strength` in V10 and full catalog/inventory UI. |
| `notifications.type` enum values (`RESPONDER_ASSIGNED`, `INCIDENT_ACCEPTED`, `AMBULANCE_ASSIGNED`, `HOSPITAL_RECOMMENDED`) (`V1`) | Checked in SQL constraint and Java enum `NotificationType`, **never created by any service** | No fan-out or lifecycle notifications emitted for dispatch/EMS/hospital events. |

---

## 4. UI-Only / Dead Code / Dummy-Payload Features

| Location | Artifact | Issue |
| :--- | :--- | :--- |
| `web-dashboard/src/app/app.ts:686-694` | `publishLabResult(appId)` | Sends hardcoded string `'Verified Panel Complete — Within Reference Range'` with zero user input, zero structured values, zero file upload, and zero confirmation. |
| `web-dashboard/src/app/core/ecc-api.service.ts:36-41, 181-186` | `updateUserStatus()`, `updateBloodInventory()` | Implemented in `EccApiService` but **never called** anywhere in `app.ts` or `app.html`. |
| `web-dashboard/src/app/app.ts:72, 96, 99, 102, 104` | `overview`, `pharmacies`, `bloodBanks`, `laboratories`, `providers` signals | Fetched every 5 seconds in `refreshAll()`, **never rendered** anywhere in `app.html`. |
| `web-dashboard/src/app/core/ecc.models.ts:38-39, 72, 126-127` | `EmsIncidentDetail.notes/timeline`, `AnalyticsOverview.incidentsByType/Priority`, `ResearchReport.benchmarks` | Fetched from backend and typed in TS models, **never rendered** in `app.html`. |
| `web-dashboard/src/app/components/spatial-map/spatial-map.component.*` | `SpatialMapComponent` | Stylized dark SVG graticule + 8-point Nile polyline (`NILE_RIVER_POINTS`); simulates a map canvas without any street tiles, street names, or routing geometry. |
| `mobile/lib/features/healthcare/connected_healthcare_page.dart:290-320, 410-436, 484-514` | Citizen Healthcare quick actions | `orderEmergencySupply` auto-picks `.first` non-Rx item with hardcoded address `'Mobile Citizen Location'`; `bookFirstLabService` blindly books `svcs.first`; `bookProviderVisit` sends hardcoded `'Mobile App Consultation Request'` without time selection. |

---

## 5. Missing Backend Integration (Cross-Tier Parity Gaps)

### A. Existing Backend Endpoints NOT Called by Angular Web Dashboard (`web-dashboard/`)
1. **Notifications:** `GET /api/notifications`, `PATCH /api/notifications/{id}/read` (0% wired).
2. **Disaster Mode & Field Triage:** `GET /api/disaster/status`, `GET /api/disaster/overview`, `POST /api/disaster/activate`, `POST /api/disaster/deactivate`, `PATCH /api/disaster/incidents/{incidentId}/triage` (0% wired in Angular despite working on Backend + Mobile).
3. **Incident Lifecycle & Details:** `PATCH /api/incidents/{id}/status`, `GET /api/incidents/{id}` (ECC cannot advance incidents to `AMBULANCE_ASSIGNED`, `IN_TRANSIT`, `HOSPITAL_SELECTED`, `AT_HOSPITAL`, `RESOLVED`).
4. **Ambulances:** `POST /api/ambulances`, `GET /api/ambulances/available`, `PATCH /api/ambulances/{id}/status`.
5. **EMS Handover Submission & History:** `POST /api/handovers`, `GET /api/handovers/{handoverId}`, `GET /api/handovers/incident/{incidentId}`.
6. **Hospital Partner & Admin Creation:** `GET /api/hospital-partner/me`, `POST /api/admin/hospitals`, `PATCH /api/admin/users/{id}/roles`, `POST /api/aed-devices`.
7. **Pharmacy Catalog & Delivery Creation:** `GET /api/medicines`, `GET /api/medicines/search`, `GET /api/pharmacies/{id}/inventory`, `PUT /api/pharmacies/{id}/inventory/{medicineId}`, `POST /api/pharmacies`, `POST /api/medical-deliveries`.
8. **Lab Services & Status:** `GET /api/laboratories/{labId}/services`, `POST /api/laboratories/{labId}/services`, `PATCH /api/lab-appointments/{appId}/status`, `GET /api/lab-appointments/{appId}/report`, `POST /api/laboratories`.
9. **Doctor Providers:** `POST /api/medical-providers`, `POST /api/provider-appointments/{appId}/cancel`.
10. **WebSocket `/ws`:** 0% STOMP integration in Angular.

### B. Existing Backend Endpoints NOT Called by Flutter Mobile App (`mobile/`)
1. **Healthcare Citizen & Patient Tracking:** `GET /api/medicines`, `GET /api/medicines/search`, `GET /api/pharmacies/orders/mine`, `GET /api/pharmacies/orders/{id}`, `GET /api/blood-banks/{id}/inventory`, `GET /api/blood-requests`, `GET /api/lab-appointments/mine`, `GET /api/lab-appointments/{id}/report`, `GET /api/provider-appointments/mine`, `POST /api/provider-appointments/{id}/cancel`, `GET /api/medical-deliveries/track/{code}` (method exists in repo, not surfaced in UI).
2. **Hospital Partner Status:** `GET /api/hospital-partner/me`.
3. **EMS Handover Creation & Ambulance Updates:** `POST /api/handovers`, `PATCH /api/ambulances/{id}/status`, `PATCH /api/incidents/{id}/status` (only `CANCELLED` wired for citizen).
4. **Notification Title/Body & Push:** `NotificationsRepository` ignores `title` and `body` fields already returned by `GET /api/notifications`, and mobile has no WebSocket user notification subscription or FCM token registration.

---

## 6. Broken or Incomplete Workflows

1. **Duplicate Flyway V9 Migration (Startup Failure Blocker):**
   - `V9__map_disaster_persistence_and_spatial_alignment.sql` is committed and already applied in live PostgreSQL.
   - Staged `V9__notification_unread_index.sql` shares version prefix `V9__`. Flyway refuses to boot when two `V9__*` files exist on the classpath.
2. **Failing `SecurityRbacWebMvcTest` (7/7 Errors):**
   - Staged `JwtAuthenticationFilter` injects `UserAccountRepository` to verify `existsByIdAndEnabledTrue(userId)`, but `SecurityRbacWebMvcTest` lacks `@MockitoBean private UserAccountRepository userAccountRepository;`, causing all 7 `@WebMvcTest` methods in that suite to fail context startup.
3. **Flutter SOS Citizen Payload Hardcodes Type & Drops Notes:**
   - `mobile/lib/features/emergency/emergency_repository.dart:220` hardcodes `'emergencyType': 'MEDICAL'` and omits `notes` during online SOS creation (`TriageSheet` / `SosConfirmationSheet`), preventing citizens from submitting `CARDIAC`, `TRAUMA`, `ACCIDENT`, or `OTHER` online (unlike `OfflineEmergencyPage` which lets users pick types and enter notes).
4. **Incident Lifecycle Progression & Smart ER Hospital Binding Gaps:**
   - Neither Angular ECC nor Mobile EMS exposes transitions for `AMBULANCE_ASSIGNED -> IN_TRANSIT -> HOSPITAL_SELECTED -> AT_HOSPITAL -> RESOLVED` or persistent ambulance/hospital binding (`incidents.assigned_ambulance_id` / `assigned_hospital_id` do not yet exist).
   - Mobile `SmartErRepository.confirmDestination()` (`mobile/lib/features/ems/smart_er_repository.dart:58-73`) only calls `PATCH /api/incidents/{id}/status` with `HOSPITAL_SELECTED`, which omits `hospitalId` and fails with `409 INVALID_STATUS_TRANSITION` unless EMS was assigned first.
5. **Prescription Medication Blocking Without Verification Path:**
   - `HealthcareService.placeMedicineOrder()` rejects every prescription medicine (`403 PRESCRIPTION_REQUIRED`), with no endpoint or UI to upload a prescription or allow a pharmacist to verify and approve it.
6. **Blood Request Fulfillment Disconnected from Blood Inventory:**
   - `HealthcareService.updateBloodRequestStatus()` sets `status = 'FULFILLED'` without checking or decrementing `blood_inventory.units_available`, allowing negative/phantom fulfillment.
7. **Angular 401 Refresh Stampede & Silent Connection Error Swallowing (`AGENTS.md` Rule #2):**
   - `web-dashboard/src/app/app.ts:405-461` uses silent `error: () => {}` on 15 of 20 polling HTTP calls and ignores `err` in 7 mutation handlers, violating `AGENTS.md` Rule #2 (must show explicit offline banner on `status === 0 / 502 / 504`).
   - `web-dashboard/src/app/core/auth.interceptor.ts` has no single-flight lock for concurrent `401` responses across parallel polling requests and does not trigger `App.onLogout()` state cleanup when refresh fails.
8. **Silent Drops in `AuditService.record(..., Map metadata)`:**
   - `AuditService.java:14-16` discards `metadata`, leaving `audit_logs.metadata` always `{}`.

---

## 7. Security Problems

| ID | Severity | Component / File | Finding |
| :--- | :---: | :--- | :--- |
| **SEC-01** | **Critical** | `HealthcareService.java`, all 6 `healthcare` controllers | **JPA Entities Exposed on the Wire & Unscoped Organization Writes:** All 6 healthcare controllers return JPA entities directly (`MedicineOrder`, `LabAppointment`, `MedicalHandover`, etc.). Furthermore, organization-role endpoints (`PHARMACIST`, `BLOOD_BANK_STAFF`, `LAB_STAFF`, `DOCTOR`, `HOSPITAL`) have **no organization-instance ownership checks** — any `PHARMACIST` can modify any pharmacy's stock, any `HOSPITAL` can update any hospital's congestion or acknowledge any handover, and any `DOCTOR` can read/modify every doctor's patient appointments and all lab appointments across the entire platform. |
| **SEC-02** | **High** | `WebSocketAuthorizationInterceptor.java` | **Disabled User Bypass on STOMP `CONNECT`:** Unlike the staged `JwtAuthenticationFilter`, `WebSocketAuthorizationInterceptor.authenticate()` does **not** check `users.existsByIdAndEnabledTrue(userId)`, allowing disabled/deleted accounts to open STOMP connections until JWT expiry. Also lacks per-user notification topic isolation (`/topic/users/{userId}/notifications`). |
| **SEC-03** | **High** | `HealthcareService.java` (13 read endpoints), `IncidentController.java`, `ProfileController.java`, `NotificationController.java`, `TrainingController.java`, `UserController.java` | **Missing `@PreAuthorize` & Unvalidated Status Strings:** 13 healthcare read endpoints plus `IncidentController`/`ProfileController`/`NotificationController`/`TrainingController`/`UserController` methods omit explicit `@PreAuthorize` annotations (relying implicitly on `SecurityConfig.anyRequest().authenticated()`); `HealthcareService` status updaters accept arbitrary unvalidated strings without state-machine checks. |
| **SEC-04** | **High** | `web-dashboard/src/app/app.html`, `auth.service.ts` | **Unguarded Angular Portal Tabs & `localStorage` Session Storage:** 6 of 8 Angular tabs (`overview`, `map`, `hospitals`, `pharmacy`, `bloodbank`, `providers`) render regardless of role (even a `USER` sees `Fulfill Request`), all org queues render globally without tenant scoping, and JWT + refresh token are persisted together in `localStorage` (`smartaid_ecc_session_v1`). |
| **SEC-05** | **Medium** | `mobile/android/app/src/main/AndroidManifest.xml`, `network_security_config.xml`, `build.gradle.kts` | **Global Android Cleartext Traffic & Debug Signing in Release:** `AndroidManifest.xml` sets `usesCleartextTraffic="true"` and `network_security_config.xml` sets `<base-config cleartextTrafficPermitted="true">`, allowing plaintext HTTP to arbitrary hosts even in release builds; `build.gradle.kts` signs `release` builds with `signingConfigs.getByName("debug")`. |
| **SEC-06** | **Medium** | `scripts/view-database.ps1`, `database/init_smartaid.sql`, `SmartAidDemoSeeder.java` | **Hardcoded Local Passwords in Helper Scripts:** `view-database.ps1` and `init_smartaid.sql` contain hardcoded local DB passwords (`smartaid-local-only-rotate-before-production-91!`). Safe only as local dev fixture; must never be reused in non-local environments. |
| **SEC-07** | **Low** | `IncidentService.java` | **Optional `Idempotency-Key`:** `POST /api/incidents` permits missing `Idempotency-Key` header, leaving non-idempotent clients vulnerable to duplicate SOS creation on network retry. |

---

## 8. Duplicate or Inconsistent Implementations

1. **Duplicate Flyway `V9` Scripts:** `V9__map_disaster_persistence_and_spatial_alignment.sql` (committed & applied) vs `V9__notification_unread_index.sql` (staged uncommitted).
2. **Contradictory Audit/Contract Docs in `docs/`:** `docs/implementation/*`, `docs/CODE_AUDIT.md`, `docs/TECHNICAL_CONTRACTS.md`, and `docs/API_ENDPOINTS_GENERATED.md` (staged from `main` `17eb39a`) conflict with `docs/agent/IMPLEMENTATION_AUDIT.md`, `docs/agent/FEATURE_TRACEABILITY_MATRIX.md`, and the actual codebase at `ff81f00`.
3. **Duplicate Incident Response Mapping & Endpoints:**
   - `GET /api/incidents/mine` and `GET /api/incidents/my` (compatibility alias)
   - `PATCH /api/incidents/{id}/status` and `POST /api/incidents/{id}/status`
   - `POST /api/volunteers/incidents/{id}/accept` and `POST /api/incidents/{id}/accept`
   - `GET /api/smart-er/incidents/{id}/recommendations`, `GET /api/smart-er/{id}`, and `GET /api/hospitals/recommendation/{id}`
   - `GET /api/handovers/incident/{id}` and `GET /api/incidents/{id}/handover`
   *(Keep compatibility aliases intact to avoid breaking existing clients, and document them as deprecated aliases in the API contract.)*
4. **Duplicate ETA & Weight Configuration:**
   - `SmartDispatchService` uses hardcoded `30 km/h` (`0.5 km/min`) and hardcoded weights (`0.45/0.25/0.20/0.10`), ignoring `system_settings('smart_dispatch.weights')`.
   - `SmartErService` uses `SmartErProperties` (`application.yml`), while `AnalyticsService` duplicates the exact scoring formula in `evaluateScore()` with its own `Math.max(0, 100 - eta*2.5)` formula rather than delegating to `SmartErService`.
5. **Monolithic Service Coupling:** `HealthcareService.java` is 565 lines handling 6 distinct domains (Pharmacy, Blood Bank, Lab, Providers, Deliveries, Handovers), and `web-dashboard/src/app/app.ts` + `app.html` (`2,041` combined lines) cram all 8 portals into one component without Angular Router routes.
6. **Mobile vs Web UI Paradigm Divergence:** Mobile separates `HomePage`, `VolunteerDashboardPage`, `EmsDashboardPage`, `AdminDashboardPage`, and `OrganizationPortalPage` by role, whereas Web lumps every role into a single `App` shell with unguarded tabs.

---

## 9. Build and Deployment Problems

1. **Git Uncommitted Merge State (`recovery/laptop-primary-2026-12-02`):** Working tree is currently mid-merge (`All conflicts fixed but you are still merging`), mixing `ff81f00` with staged PR #26 patches.
2. **Git LFS Tracking Build Artifacts (`.gitattributes`):** `backend/target/**`, `mobile/build/**`, `mobile/.dart_tool/**`, `SmartAid-V1.apk`, and `SmartAid-V2.apk` are tracked in `.gitattributes` via Git LFS. Unresolved LFS pointers in `backend/target/**` or `mobile/build/**` break clean Maven/Flutter builds until cleaned or resolved.
3. **Backend Maven Test Failure (`SecurityRbacWebMvcTest`):** Staged `JwtAuthenticationFilter` change broke all 7 tests in `SecurityRbacWebMvcTest` (context load error due to missing `@MockitoBean UserAccountRepository`).
4. **Java Compiler vs Runtime Drift:** `pom.xml` was bumped to `<java.version>21</java.version>` in the staged diff, while `.env.example` and `docs/agent/IMPLEMENTATION_AUDIT.md` still document Java 17 bytecode release with JDK 21 runtime.
5. **Flutter Sandbox Test Execution & Local Proxy Interference:** Windows sandbox shells inject lowercase `http_proxy`/`https_proxy` (`127.0.0.1:55911`); running `flutter test` without `no_proxy` fails on loopback `flutter_tester` WebSocket upgrade (`HTTP 403`) and `dart analyze` without `--suppress-analytics`/`no_proxy` stalls. Setting `$env:no_proxy='127.0.0.1,localhost'; $env:NO_PROXY='127.0.0.1,localhost'` and passing `--no-pub` / `--suppress-analytics` runs all 97 mobile tests and analyzer cleanly.
6. **Zero Backend DB/Context Integration Tests & Zero CI Workflow:** All 19 backend `*Test.java` files are unit/WebMvc mock tests — Flyway migrations (`V1`–`V9`+) and Hibernate `ddl-auto: validate` are not verified automatically inside `mvnw test` (no Testcontainers/H2-PG profile), and no `.github/workflows` CI pipeline exists.
7. **Angular Bundle & Map/STOMP Dependencies Missing:** `web-dashboard/package.json` lacks `@stomp/stompjs`, `leaflet` / `@types/leaflet` (or `maplibre-gl`), and Angular `angular.json` CSS budget (`12kB` warn / `16kB` error) will require modular feature components (instead of growing monolithic `app.css`/`app.html`) as portals are separated.
8. **Mobile Missing Notification Dependencies & Android Device Absence:** `mobile/pubspec.yaml` lacks `firebase_messaging` and `flutter_local_notifications`; `adb devices` reports `0` attached devices/emulators for on-device push/GPS verification.
