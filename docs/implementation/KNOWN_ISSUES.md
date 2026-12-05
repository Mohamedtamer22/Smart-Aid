# Smart Aid — Known Issues & Remediation Tracker (Reconciled Live State, M0 / R1)

**Audit Date:** 2026-12-04  
**Workspace:** `d:\hamo\Projects\SmartAid` (`recovery/laptop-primary-2026-12-02` @ `ff81f00` + staged/uncommitted changes)

> **Previously Resolved Since Dec 2 Snapshot:** Duplicate `V9__notification_unread_index.sql` was removed and folded into `V10` (`P2-01` DONE); `SecurityRbacWebMvcTest` was fixed (`9/9` pass, `80/80` backend tests pass, `P3-01a` DONE); `WebSocketAuthorizationInterceptor` now verifies `users.existsByIdAndEnabledTrue(userId)` and blocks client `SEND` (`P3-01b`/`P4-02` DONE); `DisasterModeState` is persisted in `V9`; `AuditService.record(..., Map)` persists JSONB `metadata`; `SystemWeightsService` reads `system_settings`; `ambulance_tracking` records breadcrumbs; `NotificationOrchestratorService` + `NotificationRelayScheduler` implement the transactional outbox (`P4-01` DONE).

---

## 1. Security & Clinical-Safety Issues (Open for M1–M4)

| ID | Severity | Component / Evidence | Defect Description | Target Milestone |
|---|---|---|---|---|
| **KI-SEC-01** | **Critical** | `HealthcareService.java` (565 lines), all 6 `healthcare/*Controller.java` | **Raw JPA Entities Exposed & Missing Tenant Ownership Checks:** All 6 healthcare controllers serialize JPA entities directly on the wire. `OrganizationAccessGuard.java` exists in the repo **but is not injected** into `HealthcareService` — any `PHARMACIST`, `BLOOD_BANK_STAFF`, `LAB_STAFF`, or `DOCTOR` can read/mutate any other organization's inventory, orders, appointments, or results; `MedicalDeliveryController.track()` allows any authenticated user to query any tracking code. | **M1** |
| **KI-SEC-02** | **Critical** | `web-dashboard/src/app/app.ts:686-694`, `app.html` | **Hardcoded Lab Result & Unguarded Angular Tabs:** `publishLabResult(appId)` submits `'Verified Panel Complete — Within Reference Range'` with zero user input/file upload; 6 of 8 Angular tabs render for all roles (even `USER` sees `Fulfill Request`) without `authGuard`/`roleGuard`. | **M3** |
| **KI-SEC-03** | **High** | `HealthcareService.java` (`update*Status`), `BloodBankController` | **Unvalidated Status Strings & Phantom Blood Fulfillment:** Healthcare status updaters accept arbitrary uppercase strings without state-machine checks; `updateBloodRequestStatus` does not check or decrement `blood_inventory`, and `POST /api/blood-requests` permits `bloodBankId = null` (E2E `tier4-scenarios.ps1:613-623`), requiring safe resolution + `inventory_deducted` atomic guard. | **M1** |
| **KI-SEC-04** | **High** | `mobile/android/app/src/main/AndroidManifest.xml`, `network_security_config.xml`, `build.gradle.kts`, `key.properties` | **Global Cleartext HTTP & Debug Release Signing:** `AndroidManifest.xml` + `network_security_config.xml` permit cleartext traffic globally; `build.gradle.kts` signs `release` with debug keys (`key.properties` absent locally). Tighten cleartext to `localhost`/`10.0.2.2`/RFC1918 LAN only in M2, and clearly label `SmartAid-V3.apk` as debug/demo-signed in M4. | **M2 / M4** |
| **KI-SEC-05** | **Medium** | `SecurityConfig.java:43`, `.env` | **Swagger Entry Path & Local `.env` CORS Wildcard:** `SecurityConfig` permits `/swagger-ui/**` and `/v3/api-docs/**` but omits `/swagger-ui.html` (and strict `default-src 'self'` CSP needs verification with Swagger UI assets). Local `.env` (gitignored) contains trailing `,*` in `CORS_ALLOWED_ORIGINS` (document recommendation without modifying user secrets). | **M1 / M4** |
| **KI-SEC-06** | **Low** | `IncidentService.java`, `scripts/view-database.ps1`, `database/init_smartaid.sql` | **Optional `Idempotency-Key` & Local Dev Fixture Passwords:** `POST /api/incidents` permits absent `Idempotency-Key` (legacy client compat); helper scripts contain documented local dev-only DB credentials (`smartaid-local-only-rotate-before-production-91!`). | **Documented** |

---

## 2. Backend Functional & Parity Gaps (Open for M1)

| ID | Severity | Evidence | Defect Description | Target Milestone |
|---|---|---|---|---|
| **KI-BE-01** | **High** | `healthcare/*`, `V10` tables/entities | **Unwired Phase 7 Entities & Endpoints:** `BloodDonorProfile`, `BloodDonationOffer`, `MedicineDonation`, `MedicineAssistanceRequest`, and `MultipartUploadConfig` exist as files but have zero service/controller endpoints (`GET/PUT /api/blood-donors/me`, `/api/blood-donation-offers/**`, `/api/blood-requests/{id}/matching-donors`, `POST /api/medicines`, `GET /api/pharmacies/{id}/orders`, `POST /api/pharmacies/orders/{id}/verify-prescription`, `/api/medicine-donations/**`, `/api/medicine-assistance-requests/**` with `PESSIMISTIC_WRITE` + `EXPIRED_BLOCKED`, `PATCH /api/laboratories/{labId}/services/{serviceId}`, `POST`/`GET /api/lab-appointments/{appId}/result-file` with `nosniff`, `GET /api/medical-providers/me`, `PUT /me/duty`, `GET /api/doctors/me/cases`). | **M1** |
| **KI-BE-02** | **High** | `AdminController.java`, `HospitalPartnerController.java` | **Missing Admin Organization Verification Queue:** `hospital_partner_requests` and `verification_status` columns on pharmacies/blood banks/labs exist in `V10`, but `GET /api/admin/organizations/pending` and `POST /api/admin/organizations/{orgType}/{id}/verify` are not yet implemented. | **M1** |
| **KI-BE-03** | **High** | `EmergencyNotificationService.java:605-687`, `HealthcareService.java` | **Missing Notification Wiring (`#13–#14`, `#17–#30`):** `notifyHandoverCreated` and `notifyHandoverAcknowledged` are implemented in `EmergencyNotificationService` but never called from handover methods; healthcare events `#17–#30` have no emitter service wired yet. | **M1** |
| **KI-BE-04** | **Medium** | `EmsService.java:302-315` | **`selectHospital` Rejects Early Statuses:** `EmsService.selectHospital` throws `409 INVALID_STATUS_TRANSITION` from `SEARCHING` or `RESPONDER_ASSIGNED`, breaking single-step SmartER hospital selection unless EMS was assigned first. Must record `EMS_ASSIGNED -> HOSPITAL_SELECTED` in `incident_status_history`. | **M1** |
| **KI-BE-05** | **Medium** | `AnalyticsService.java:323-331`, `SmartErService.java` | **Duplicated Smart ER Scoring Formula:** `AnalyticsService.evaluateScore()` duplicates `SmartErService` weights/scoring instead of delegating to `SmartErService`. | **M1** |
| **KI-BE-06** | **Medium** | `backend/src/test/java/**` | **Mock-Only Backend Tests:** All 80 backend tests use Mockito/WebMvc; zero live PostgreSQL/Flyway/STOMP integration tests run inside `mvnw test`. | **M4** |

---

## 3. Flutter Mobile Gaps (Open for M2)

| ID | Severity | Evidence | Defect Description | Target Milestone |
|---|---|---|---|---|
| **KI-MO-01** | **High** | `mobile/lib/features/emergency/emergency_repository.dart:220`, `sos_controller.dart` | **Hardcoded SOS Type & Stale Idempotency Key:** Online SOS hardcodes `'emergencyType': 'MEDICAL'` and drops `notes`; `SosController` must clear `_pendingIdempotencyKey` on `reset()` and regenerate when payload changes after failure (`409 IDEMPOTENCY_KEY_REUSED`). | **M2** |
| **KI-MO-02** | **High** | `mobile/lib/features/ems/smart_er_repository.dart`, `ems_dashboard_page.dart`, `active_emergency_page.dart` | **Incomplete EMS/SmartER Binding:** `confirmDestination` calls `PATCH /api/incidents/{id}/status` without `hospitalId`; UI lacks ambulance/doctor assignment, handover creation, and route display. | **M2** |
| **KI-MO-03** | **High** | `mobile/pubspec.yaml`, `core/notifications/`, `features/notifications/` | **Missing Notification Channels, STOMP User Feed & Inbox Fields:** `NotificationsRepository` ignores `title`/`body`; lacks `/unread-count`, `/read-all`, `/preferences`, click-to-open `actionRoute`, dynamic JWT refresh in `IncidentSocket` `beforeConnect`, `/topic/users/{id}/notifications` + `/topic/disaster`, and `flutter_local_notifications` (requires clearing sandbox proxy vars for `pub get` + Gradle core library desugaring + `FLUTTER_TEST` guard). | **M2** |
| **KI-MO-04** | **High** | `mobile/lib/features/healthcare/`, `features/map/` | **Incomplete Healthcare & Map Layers:** Citizen healthcare auto-picks `.first` medicine/lab service and lacks Blood Donor/Offers, Medicine Donations/Assistance, Lab results + authenticated Bearer `/result-file` viewer, and full 5 Org Portals; `LiveMapPage` lacks pharmacy/lab/blood-bank/doctor layers and route polylines. | **M2** |

---

## 4. Angular Web Dashboard Gaps (Open for M3)

| ID | Severity | Evidence | Defect Description | Target Milestone |
|---|---|---|---|---|
| **KI-NG-01** | **Critical** | `web-dashboard/src/app/app.ts:405-461`, `core/auth.interceptor.ts` | **Silent Connection Error Swallowing (`AGENTS.md` #2) & 401 Refresh Stampede:** 15 polling calls use `error: () => {}` and 7 mutation handlers ignore errors; `auth.interceptor.ts` lacks single-flight lock and does not distinguish `0/502/504` network outages (preserve session + show offline banner) from `401/403` token revocation. | **M3** |
| **KI-NG-02** | **High** | `web-dashboard/src/app/app.ts`, `app.html` (`2,041` lines) | **Monolithic Unrouted Shell & Polling Storm:** All portals live in one component (`activeTab` signal) with 23-call `5s` polling, zero `@stomp/stompjs` realtime, zero Notification Inbox/SOS Banner, and no Disaster Mode view. | **M3** |
| **KI-NG-03** | **High** | `web-dashboard/src/app/components/spatial-map/*` | **No Street-Level Map Tiles or Routing:** Custom dark SVG coordinate grid with 8-point Nile polyline (`NILE_RIVER_POINTS`), no OSM/Leaflet tiles, no healthcare org markers, no route polylines, hardcoded English labels. | **M3** |
| **KI-NG-04** | **High** | `web-dashboard/src/app/app.html`, `core/i18n.ts`, `styles.css` | **Unbuilt Dedicated Portals, Incomplete i18n/RTL & WCAG Gaps:** Doctor and Lab are merged; Blood Bank/Pharmacy/Hospital/Admin portals omit most backend APIs; 80+ strings/enums untranslated in Arabic mode; missing RTL mirroring, skip link, `aria-current`, `<th scope="col">`, `>=44px` tap targets, and `<=960px` responsive drawer. | **M3** |

---

## 5. Build, E2E & External Environment Constraints (M4 / R4 / R5)

| ID | Severity | Evidence | Description & Handling |
|---|---|---|---|
| **KI-ENV-01** | **High** | `scripts/build-android-release.ps1:41-50,93`, `tunnel_url.txt` | `build-android-release.ps1` hardcodes output to `SmartAid-V2.apk` and auto-reads stale `tunnel_url.txt` (`https://comparable-cst-forbes-traveler.trycloudflare.com`). Must add `-OutputApkName SmartAid-V3.apk` (forbidding overwriting `V1`/`V2`) and opt-in `-UseTunnel`. |
| **KI-ENV-02** | **Medium** | `scripts/e2e/tier1..tier4`, `DemoOrganizationLinkSynchronizer.java` | `DemoOrganizationLinkSynchronizer` links only primary `DEMO • ...` facilities (`Nile Cardiac Center`, `Nile 24/7 Emergency Pharmacy`, etc.), whereas E2E scripts (`T1-F07-04/05`, `T3-PAIR-12..14`, `T4-SCEN-02/04`) use `Select-Object -First 1` alphabetically (hitting unowned `Cairo Cardiac Unit` / `Zamalek Care Pharmacy` -> `403` once `OrganizationAccessGuard` is wired) and deplete `O-` blood inventory without restoring in `finally`. Fix in M4. |
| **KI-ENV-03** | **Info** | Local host environment | **Unverified External Dependencies (Must Be Documented Transparently per R4/R5):** (1) No `FCM_CREDENTIALS_PATH` or `mobile/android/app/google-services.json` locally -> backend uses `SandboxFcmPushAdapter` (`LOCAL_SANDBOX`); (2) No real `GOOGLE_MAPS_API_KEY` in `.env`; (3) No `mobile/android/key.properties` release keystore; (4) `adb devices` = `0` devices, `emulator -list-avds` = `0` AVDs; (5) Windows shell injects `http_proxy`/`https_proxy` (`127.0.0.1:55911`) requiring `no_proxy='127.0.0.1,localhost'` + `--no-pub` for `flutter test` and cleared proxy vars for `flutter pub get`. |
