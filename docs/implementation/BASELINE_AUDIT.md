# Smart Aid — Baseline Audit (Reconciled Live State, M0 / R1)

**Audit Date:** 2026-12-04  
**Workspace:** `d:\hamo\Projects\SmartAid`  
**Git Branch / Commit:** `recovery/laptop-primary-2026-12-02` at `ff81f00` + staged/uncommitted user work (preserved intact; never run `git reset --hard`)  
**Framing (`AGENTS.md` Rule #1):** Smart Aid is strictly a safety-aware research and coordination software prototype. It is **not** a certified medical device, diagnostic engine, or replacement for official emergency numbers (`123` / `911`).

> **Note on Earlier Audit Drift:** Prior files in `docs/implementation/*` reflected an obsolete `main` (`17eb39a`) snapshot (`44` tables, `117` endpoints, in-memory disaster mode, no `MapController`, no outbox). This reconciled audit and all companion `docs/implementation/contracts/*.md` files reflect **direct verification of the live repository and PostgreSQL 18 database on 2026-12-04**.

---

## 1. Verified Runtime & Test Baseline

| Subsystem | Verification Command | Observed Result | Verified Architecture & Live Reality |
|---|---|---|---|
| **PostgreSQL 18 + PostGIS** (`127.0.0.1:5432/smartaid`) | `powershell -NoProfile -ExecutionPolicy Bypass -File scripts/view-database.ps1` | **LIVE & POPULATED** (`55` tables in `public` = `53` app tables + `flyway_schema_history` + `spatial_ref_sys`; `flyway_schema_history` = `10` rows) | Flyway `V1` through `V10__unified_notifications_and_healthcare_workflows.sql` are all applied. Duplicate `V9__notification_unread_index.sql` was removed and folded into `V10`. Preserved live counts: `214` users, `108` incidents, `2,186` notifications, `13` blood requests, `12` medicine orders, `11` lab appointments, `11` provider appointments, `7` handovers, `13` deliveries, `1` disaster_mode_state. `ambulance_tracking` and the 8 new `V10` tables currently have `0` rows. |
| **Spring Boot 3.5.7 Backend** (`backend/`) | `cd backend; . ..\scripts\use-backend-java.ps1; .\mvnw.cmd -o test` | **80 run, 0 failures, 0 errors** (Exit `0`) | Compiles on JDK 21 (`pom.xml` `<java.version>21</java.version>`). **135 live REST mappings across 24 controllers** (`API_ENDPOINTS_GENERATED.md`). All 80 tests are mock/WebMvc unit tests (zero live PostgreSQL/STOMP integration tests yet). |
| **Angular 21 Web Dashboard** (`web-dashboard/`) | `cd web-dashboard; npx ng test --watch=false; npx ng build` | **5 test files, 22 passed**; production build succeeded (Exit `0`) | Untouched in `git status`. Monolithic `App` component (`app.ts` 808 lines, `app.html` 1,233 lines), custom dark SVG `SpatialMapComponent` (no street tiles), `5s` 23-call HTTP polling storm, `0` STOMP integration, `0` notification inbox UI, silent `error: () => {}` handlers (`AGENTS.md` Rule #2 violation). |
| **Flutter Mobile App** (`mobile/`) | `cd mobile; $env:no_proxy='127.0.0.1,localhost'; $env:NO_PROXY='127.0.0.1,localhost'; flutter test --no-pub; dart analyze --suppress-analytics` | **97 / 97 tests passed**; `dart analyze`: **No issues found!** (Exit `0`) | Only 2 files modified (`app_config.dart`, `api_client.dart`). Citizen online SOS hardcodes `'MEDICAL'` and omits `notes`; `SosController` idempotency key reset issue; `SmartErRepository.confirmDestination` omits `hospitalId`; lacks `flutter_local_notifications`, user notification inbox/preferences wiring, healthcare map layers/routes, and Phase 7 citizen/org portal workflows. |
| **Android Devices / Emulators & Root APKs** | `adb.exe devices`; `emulator.exe -list-avds`; `Get-FileHash SmartAid-V*.apk` | **0 devices attached**, **0 AVDs configured** | Root APKs (Git LFS, must remain byte-identical): `SmartAid-V1.apk` (`59,719,478` bytes, SHA256 `C97D94EBA6F88CC043BD544E7D16BCE5189AF08B070ED141142B5CA5F2128B9C`) and `SmartAid-V2.apk` (`60,958,662` bytes, SHA256 `0DB215055C3EA9A529B69E82A9D7A357548E8E1B4EB53F40EF4A04AC22700235`). Target release candidate: `SmartAid-V3.apk`. |

---

## 2. Architecture as Built (24 Controllers, 135 Endpoints, 53 App Tables)

Modular monolith under `com.smartaid.platform`:
`admin`, `analytics`, `audit`, `auth`, `common`, `config`, `demo`, `disaster`, `ems`, `exception`, `healthcare`, `incident`, `map`, `notification`, `profile`, `resource`, `security`, `smarter`, `training`, `triage`, `volunteer`, `websocket`.

### Completed Uncommitted / Staged Backend Progress (Phases 2, 3 & 4)
1. **Database (`V10__unified_notifications_and_healthcare_workflows.sql`):** Applied cleanly on PostgreSQL 18 + PostGIS (`53` application tables; `55` total including `flyway_schema_history` and `spatial_ref_sys`). Added 8 tables (`notification_events`, `notification_deliveries`, `user_push_tokens`, `user_notification_preferences`, `blood_donor_profiles`, `blood_donation_offers`, `medicine_donations`, `medicine_assistance_requests`), folded `idx_notifications_unread`, widened `chk_notifications_type` (36 values), and added incident binding, org ownership/verification, Rx, blood request stock-deduction guard, and lab catalog/result columns.
2. **Security & STOMP Auth (`P3-01a`, `P3-01b`, `P4-02`):**
   - `JwtAuthenticationFilter` verifies `users.existsByIdAndEnabledTrue(userId)` (fail-closed on `DataAccessException`). `SecurityRbacWebMvcTest` passes (`9/9`).
   - `WebSocketAuthorizationInterceptor` checks `existsByIdAndEnabledTrue(userId)` on `CONNECT`, blocks client `SEND` frames, and authorizes `/topic/incidents/{id}`, `/topic/users/{userId}/notifications`, `/topic/ecc/incidents`, `/topic/disaster`, and `/topic/portals/{hospital,pharmacy,blood-bank,laboratory,doctor}/{orgId}`.
   - Explicit `@PreAuthorize` annotations added across all protected controllers.
3. **Emergency Lifecycle, Routing & Map (`P3-02`, `P3-03`):**
   - `EmsController` / `EmsService`: `POST /api/ems/incidents/{id}/assign-ambulance`, `select-hospital`, `assign-doctor`.
   - `HospitalController` / `HospitalService`: `GET /api/hospitals/me/cases`, `POST /api/hospitals/me/cases/{incidentId}/acknowledge`, `PATCH /api/hospitals/{id}/capabilities`, and `OrganizationAccessGuard` check on `PATCH /api/hospitals/{id}/capacity`.
   - `AmbulanceController`: persists GPS breadcrumbs to `ambulance_tracking` and exposes `GET /api/ambulances/{id}/tracking`.
   - `AuditService`: persists JSONB `metadata`. `SystemWeightsService`: reads `system_settings` weights for `SmartDispatchService` and `SmartErService`.
   - `MapController` / `MapService` + `OsrmRoutingClient`: `GET /api/map/feed` supports pharmacies, blood banks, laboratories, medical providers, and routes; `GET /api/map/route` supports OSRM with automatic `HAVERSINE_FALLBACK` and prototype disclaimer.
   - `DemoOrganizationLinkSynchronizer`: auto-links the 5 demo organization users (`demo.hospital`, `demo.pharmacist`, `demo.bloodbank`, `demo.lab`, `demo.doctor`) to their primary `DEMO • ...` facilities on startup.
4. **Unified Notification Outbox (`P4-01`):**
   - `NotificationOrchestratorService` persists `notification_events` + deduplicated `notifications` + `notification_deliveries` (`IN_APP`, `WEBSOCKET`, `FCM`) in-transaction and dispatches WebSocket + FCM strictly `afterCommit`.
   - `NotificationRelayScheduler` retries failed/pending deliveries with exponential backoff (`15s -> 60s -> 5m -> 15m -> 60m`).
   - `ZeroPhiPushSanitizer` scrubs clinical/PII values from FCM payloads; `FcmConfig` injects `FirebaseFcmPushAdapter` when configured or `SandboxFcmPushAdapter` (`LOCAL_SANDBOX`) locally.
   - `NotificationController` exposes all 8 notification/token/preference endpoints.
   - `EmergencyNotificationService` emits canonical events `#1–#16` (`#13 HANDOVER_CREATED` and `#14 HANDOVER_ACKNOWLEDGED` are implemented in `EmergencyNotificationService` but not yet called from `HealthcareService`).
5. **Prepared Phase 7 Artifacts (Not Yet Wired):**
   - `BloodDonorProfile*`, `BloodDonationOffer*`, `MedicineDonation*`, `MedicineAssistanceRequest*`, `OrganizationAccessGuard`, and `MultipartUploadConfig` exist in `backend/`, awaiting M1 service/controller wiring.

---

## 3. Remaining Implementation Milestones (M1–M4)

See `KNOWN_ISSUES.md` and `FEATURE_MATRIX.md` for itemized gaps:
- **M1 (Backend Phase 7 & Healthcare Notifications):** Decompose 565-line `HealthcareService` into focused domain services; replace raw JPA entity wire responses with DTOs preserving all JSON field names; enforce `OrganizationAccessGuard` & validated state machines (preserving E2E direct transitions); wire Blood Donor/Offers/Matching (`bloodBankId == null` resolution + `inventory_deducted` guard), Pharmacy Rx verification (`RX_PENDING`), safe Medicine Donations & `PESSIMISTIC_WRITE` Assistance Allocation (`EXPIRED_BLOCKED`), Lab catalog edits, home collection, structured+file results (`POST` & `GET /result-file` with `nosniff`), Doctor duty/cases, Admin org verification queue, events `#13–#14` and `#17–#30`, `EmsService.selectHospital` `SEARCHING`/`RESPONDER_ASSIGNED` support, `SecurityConfig` `/swagger-ui.html` permit, and `AnalyticsService -> SmartErService` delegation.
- **M2 (Flutter Mobile Client):** Citizen SOS `emergencyType` + `notes`, `SosController` idempotency reset, `SmartErRepository.confirmDestination` (`POST /api/ems/incidents/{id}/select-hospital`), `ActiveEmergencyPage`/`EmsDashboardPage` ambulance/hospital/doctor/handover & routes, `LiveMapPage` healthcare layers + route polylines + bilingual legend, unified Notification Center + STOMP `/topic/users/{id}/notifications` + `flutter_local_notifications` channels (`FLUTTER_TEST`-guarded), Citizen Healthcare + 5 Org Portals (EN/AR RTL, authenticated Bearer `/result-file` fetch), Android desugaring/Proguard/network security hardening, `pubspec.yaml` version bump (`1.0.2+3`).
- **M3 (Angular Web Dashboard):** Modularize monolithic `App` into lazy Router portals for all 9 roles + `/disaster` (`authGuard`/`roleGuard`), single-flight 401 refresh + `AGENTS.md` #2 offline error banner (zero silent `error: () => {}`), `@stomp/stompjs` `RealtimeService` + Notification Inbox/SOS Banner/audio toggle, Leaflet + OSM street map (with SVG fallback) + 9 layers + route polylines, all 7 dedicated portals (real Lab result modal + authenticated Blob `/result-file` download), 100% EN/AR RTL & WCAG 2.1 AA compliance.
- **M4 (QA, E2E, `SmartAid-V3.apk` & Final Reports):** Live DB/STOMP/RBAC integration tests, `scripts/e2e/` owned-facility updates + `O-` blood inventory restore, `scripts/build-android-release.ps1` `-OutputApkName SmartAid-V3.apk` + opt-in `-UseTunnel`, full test/runtime verification, and R5 reports (`PHASE_4_HEALTHCARE_REPORT.md`, `FINAL_QA_REPORT.md`, `APK_RELEASE_REPORT.md`).
