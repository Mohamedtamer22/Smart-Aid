# Smart Aid — Feature Traceability Matrix (Reconciled Live State, M0 / R1)

**Audit Date:** 2026-12-04  
**Workspace State:** `recovery/laptop-primary-2026-12-02` @ `ff81f00` + staged/uncommitted backend work (`V10` applied, `80` backend tests pass, `97` Flutter tests pass, `22` Angular tests pass).  
**Legend:** **Built** = backend, PostgreSQL, and client UI wired & tested. **Backend Ready / Client Pending** = backend + DB complete, Flutter/Angular integration remaining in M2/M3. **Partial** = core infrastructure or schema exists, key business/security/UI workflows remaining in M1–M3. **Not Built** = no runtime implementation yet.

---

## 1. Emergency Core, Dispatch & Spatial Maps

| Feature | Status | Backend / DB | Flutter Mobile | Angular Web | Remaining Gaps (M1–M4) |
|---|---|---|---|---|---|
| Citizen SOS creation (`POST /api/incidents`) | **Partial** | **Built** (`V1`, `V7` advisory lock `Idempotency-Key`, triage, `SOS_CREATED` + `VOLUNTEER_MATCHED`) | **Partial** (`emergency_repository.dart:220` hardcodes `'MEDICAL'`, drops `notes`; `SosController` reuses stale idempotency key on retry after edit) | N/A (operator ECC) | M2: Expose `emergencyType` + `notes` in online SOS confirmation & reset/regenerate idempotency key in `SosController`. |
| Incident state machine (`NEW -> ... -> RESOLVED/CANCELLED`) | **Built** | **Built** (`IncidentStatus.allowedNext()`, `incident_status_history`) | **Built** (citizen cancel, active emergency view) | **Partial** (`PATCH /status` not wired in ECC controls) | M3: Wire ECC incident lifecycle transitions & detail drawer. |
| Volunteer onboarding, availability, location & mission lifecycle | **Built** | **Built** (`V3`, `MissionStatus`, `VolunteerController`) | **Built** (`VolunteerDashboardPage`, `NearbyIncidentsPage`) | N/A | M2: Add notification bell badge on Volunteer dashboard. |
| Multi-responder coordination (up to 3 responders, deadlock-free) | **Built** | **Built** (`V8`, `EmsService.assignResponders` UUID-sorted `FOR UPDATE`) | **Built** (`_MultiResponderDispatchSheet`) | **Built** (`ResponderDispatchPanelComponent`) | — |
| EMS ambulance, hospital & doctor binding + tracking history | **Backend Ready / Client Pending** | **Built** (`V10` `incidents.assigned_*`, `EmsController` `assign-ambulance`/`select-hospital`/`assign-doctor`, `ambulance_tracking`) | **Partial** (`SmartErRepository.confirmDestination` calls `PATCH /status` without `hospitalId`; no ambulance/doctor/handover UI) | **Partial** (no ambulance create/status, no `assign-ambulance`/`select-hospital`/`assign-doctor`, no `POST /handovers`) | M1: Allow `EmsService.selectHospital` from `SEARCHING`/`RESPONDER_ASSIGNED`. M2/M3: Wire full EMS dispatch, ambulance tracking & handover forms. |
| Smart ER multi-criteria hospital scoring & DB weights | **Built** | **Built** (`SmartErService`, `SystemWeightsService`, `V10` `er_beds_available`/`icu_beds_available`) | **Built** (`SmartErPage`, `OrganizationPortalPage`) | **Partial** (congestion slider only; lacks ER/ICU bed & incoming cases UI) | M1: Delegate `AnalyticsService.evaluateScore()` to `SmartErService`. M3: Wire `/api/hospitals/me/cases`, acknowledge & capabilities. |
| Disaster mode persistence & START triage | **Backend Ready (Web Pending)** | **Built** (`V9` `disaster_mode_state`, `triage_tag`, `DISASTER_MODE_ACTIVATED`/`DEACTIVATED`) | **Built** (`DisasterManagementPage`) | **Not Built** (0% wired) | M3: Build dedicated Disaster Mode & START triage view in Angular + STOMP `/topic/disaster` banner. |
| Street-level maps, healthcare org layers & routing | **Backend Ready / Client Pending** | **Built** (`MapController` `/feed` w/ 9 layers + `/route` w/ `OsrmRoutingClient` & `HAVERSINE_FALLBACK` + R5 disclaimer) | **Partial** (5 core layers only; lacks pharmacies/labs/blood banks/doctors & route polylines) | **Partial** (custom dark SVG grid; zero OSM street tiles, zero healthcare layers, zero routes, hardcoded EN labels) | M2: Add org layers, polylines & bilingual legend in `LiveMapPage`. M3: Upgrade `SpatialMapComponent` to Leaflet + OSM (retaining SVG offline fallback). |
| Offline emergency mode & local SOS sync | **Built** | N/A | **Built** (`OfflineEmergencyPage`, EN/AR guides, `Idempotency-Key` sync) | N/A | — |

---

## 2. Unified Notifications & Real-Time STOMP

| Feature | Status | Backend / DB | Flutter Mobile | Angular Web | Remaining Gaps (M1–M4) |
|---|---|---|---|---|---|
| Transactional Outbox (`notification_events`), Delivery Ledger (`notification_deliveries`), Retry Scheduler & Dedup (`event_key`) | **Built** | **Built** (`V10`, `NotificationOrchestratorService`, `NotificationRelayScheduler`) | N/A | N/A | — |
| Notification Inbox, Unread Count, Mark-All-Read & Preferences API | **Backend Ready / Client Pending** | **Built** (`NotificationController`: 8 endpoints incl. `/unread-count`, `/read-all`, `/push-tokens`, `/preferences`) | **Partial** (`NotificationsRepository` drops `title`/`body`; lacks `/unread-count`, `/read-all`, `/preferences`, bell badge, click-to-open) | **Not Built** (0% wired) | M2 & M3: Wire full Notification Center, unread badge, preferences & `actionRoute` navigation. |
| Authenticated STOMP `/ws` & Per-User/ECC/Disaster/Portal Topics | **Backend Ready / Client Pending** | **Built** (`WebSocketAuthorizationInterceptor`: `existsByIdAndEnabledTrue`, blocks `SEND`, 9 topic patterns) | **Partial** (`IncidentSocket` only subscribes `/topic/incidents/{id}`; static token) | **Not Built** (uses 5s 23-call polling storm) | M2 & M3: Dynamic JWT `beforeConnect`, `/topic/users/{id}/notifications`, `/topic/disaster`, `/topic/ecc/incidents`, `/topic/portals/**`, `5s` reconnect + REST resync. |
| Emergency & Disaster Event Fan-out (`#1–#16`) | **Partial** | **Built** for `#1–#12`, `#15–#16`; `#13–#14` implemented in `EmergencyNotificationService` **but unwired** | Consumes via Inbox/STOMP (M2) | Consumes via Inbox/STOMP (M3) | M1: Wire `#13 HANDOVER_CREATED` and `#14 HANDOVER_ACKNOWLEDGED` into handover service. |
| Healthcare Workflow Event Fan-out (`#17–#30`) | **Not Built** | `V10` CHECK & `NotificationType` enum ready; **0 emitters wired yet** | Pending M2 | Pending M3 | M1: Emit `#17–#30` via `NotificationOrchestratorService` with Zero-PHI push payloads. |
| FCM Push Adapter, Zero-PHI Sanitizer & Local Channels | **Partial** | **Built** (`ZeroPhiPushSanitizer`, `FirebaseFcmPushAdapter`, `SandboxFcmPushAdapter` `LOCAL_SANDBOX`) | **Not Built** (`flutter_local_notifications` & `firebase_messaging` absent; no Android channels/sound/vibration) | Optional browser `Notification` API (M3) | M2: Add `flutter_local_notifications` (with `FLUTTER_TEST` guard) + 3 Android channels + preferences. Document live FCM as unverified without `google-services.json`. |

---

## 3. Connected Healthcare Ecosystem (`V8` + `V10` Phase 7)

| Feature | Status | Backend / DB | Flutter Mobile | Angular Web | Remaining Gaps (M1–M4) |
|---|---|---|---|---|---|
| Healthcare Service Modularization, DTO Boundary & `OrganizationAccessGuard` | **Partial** | `V10` `owner_user_id` & `OrganizationAccessGuard.java` exist; **not wired** (`HealthcareService` 565 lines, raw JPA entities returned on wire, unvalidated statuses) | Consumes DTOs | Consumes DTOs | M1: Split into 6 services, return DTOs preserving all field names, enforce `OrganizationAccessGuard` & validated state machines, scope delivery tracking. |
| Smart Blood Bank (Directory, Inventory, Requests, Donors, Offers, Matching) | **Partial** | `V8` base + `V10` `blood_donor_profiles`, `blood_donation_offers`, `inventory_deducted`; entities exist, **unwired**; `updateBloodRequestStatus` ignores stock & `bloodBankId = null` | Basic request/inventory only | Basic list/fulfill only (`updateBloodInventory` dead code) | M1: Donor profile/offers/matching endpoints, `bloodBankId == null` resolution + atomic `inventory_deducted` stock decrement. M2/M3: Full Blood Bank portal & citizen donor/offer UI. |
| Smart Pharmacy (Catalog, Stock, Orders, Rx Verification, Safe Donations & Assistance) | **Partial** | `V8` base + `V10` `medicine_donations`, `medicine_assistance_requests`, Rx columns; entities exist, **unwired** | Auto-picks `.first` non-Rx item; no search/Rx/donations | Missing catalog/stock editor, medicine names, deliveries, Rx, donations | M1: `POST /api/medicines`, pharmacy-scoped orders, `RX_PENDING` + `verify-prescription`, safe pharmacy-routed donations, `PESSIMISTIC_WRITE` assistance allocation (`EXPIRED_BLOCKED`). M2/M3: Full UI. |
| Smart Lab (Catalog, Prep, Home Collection, Appointments, Structured/File Results) | **Partial** | `V8` base + `V10` prep/home-collection/file/metrics columns + `MultipartUploadConfig`; file upload/download & `PATCH` service **not wired** | Books `svcs.first`; **no** `mine` or result/file view | **Critical:** `publishLabResult` sends hardcoded string `'Verified Panel Complete — Within Reference Range'`; merged with Doctor tab | M1: `PATCH` lab service, home-collection validation, structured metrics + `POST`/`GET /result-file` (UUID path, `nosniff`, RBAC). M2/M3: Dedicated Lab portal & authenticated Bearer file viewer/download. |
| Smart Doctor / Medical Providers (Duty, Cases, Appointments) | **Partial** | `V8` base + `V10` `on_duty`, `owner_user_id`; `/me`, `/me/duty`, `/doctors/me/cases` **not wired** | Hardcoded booking notes; no duty/cases | Merged with Lab tab; lacks duty/cases | M1: Wire `/api/medical-providers/me`, `/duty`, `/api/doctors/me/cases`. M2/M3: Dedicated Doctor portal & full citizen booking/cancel UI. |
| Medical Handovers & Deliveries | **Partial** | `V8` + `V10` handover columns; missing org scoping, delivery track auth & `#13–#14` notifications | View/acknowledge in Hospital portal; missing EMS handover form | Acknowledge only; missing EMS handover creation & delivery dispatch | M1: Wire `assertDeliveryTrackAccess`, hospital handover scoping & `#13–#14` events. M2/M3: EMS handover creation & delivery tracking UI. |

---

## 4. Platform Governance, Security, i18n & Delivery

| Feature | Status | Details & Remaining Gaps |
|---|---|---|
| Auth, 9-Role RBAC & Hospital Partner / Org Verification | **Partial** | `AuthService` + `JwtAuthenticationFilter` + `SecurityRbacWebMvcTest` (`9/9`) built. Missing Admin org verification endpoints (`GET /api/admin/organizations/pending`, `POST /api/admin/organizations/{orgType}/{id}/verify`) and `/swagger-ui.html` permit in `SecurityConfig` (M1). |
| Angular Routing, Auth Refresh & Offline Transparency (`AGENTS.md` #2) | **Not Built** | Monolithic `App` with unguarded tabs, 401 refresh stampede, and 15 silent `error: () => {}` polling handlers. Must modularize into lazy RBAC routes + single-flight refresh + explicit offline banner (M3). |
| Bilingual EN (`LTR`) / AR (`RTL`) & WCAG 2.1 AA | **Partial** | Flutter has EN/AR support (needs new M2 strings); Angular `i18n.ts` leaves 80+ strings/enums untranslated in English and lacks RTL icon mirroring & WCAG fixes (M3). |
| Automated Testing & E2E Verification | **Partial** | `80` backend unit tests, `97` Flutter tests, `22` Angular tests pass. Zero live PostgreSQL/STOMP backend integration tests; `scripts/e2e/` needs owned-facility fixes + `O-` stock restore (M4). |
| Release Packaging (`SmartAid-V3.apk`) & CI | **Partial** | `SmartAid-V1.apk` & `SmartAid-V2.apk` preserved; `scripts/build-android-release.ps1` hardcodes `SmartAid-V2.apk` and auto-reads stale `tunnel_url.txt`; Android `build.gradle.kts` needs Java 8+ desugaring for `flutter_local_notifications` and tightened `network_security_config.xml` (M2/M4). No CI workflow exists. |
