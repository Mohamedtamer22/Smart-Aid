# Smart Aid — Exclusive File & Folder Ownership Matrix

**Authority:** Principal Software Architect & Multi-Agent Orchestrator  
**Coordination Rule:** No two specialist agents may edit the same file simultaneously. Any change touching a shared contract (schema, REST DTO, STOMP topic, notification event type) **must** be updated in the shared contract docs (`docs/database/`, `docs/api-contract/`, `docs/realtime-events/`, `docs/notification-matrix/`) and approved by the Principal Architect **before** client or service implementation begins.

---

## 1. Specialist Agent Roster & Exclusive Ownership

| Agent ID | Role | Primary Domain | Exclusive Owned Paths (Write Authority) | Read Dependencies (Must Consume, Never Mutate) |
| :--- | :--- | :--- | :--- | :--- |
| **PA** | Principal Architect & Orchestrator | Architecture, shared contracts, project board, PR reviews | `docs/architecture/BASELINE_AUDIT_REPORT.md`, `docs/architecture/FILE_OWNERSHIP_MATRIX.md`, `docs/architecture/PROJECT_BOARD.md`, `docs/database/*`, `docs/api-contract/*`, `docs/realtime-events/*`, `docs/notification-matrix/*`, `AGENTS.md` | Entire repository |
| **AGENT 1** | Database Architect | PostgreSQL 18, PostGIS, Flyway migrations, DDL integrity, indexes, spatial triggers | `backend/src/main/resources/db/migration/**` *(specifically removing conflicting staged `V9__notification_unread_index.sql`, preserving `V1`–`V9__map_disaster_persistence_and_spatial_alignment.sql`, and authoring `V10__*`+)*, `database/**` | `docs/database/SCHEMA_AND_ER_CONTRACT.md`, backend JPA `@Entity` definitions |
| **AGENT 2** | Spring Boot Backend Engineer | REST APIs, Spring Security, JWT, RBAC, WebSocket/STOMP, Transactional Outbox, FCM Adapter, Domain Services | `backend/pom.xml`, `backend/src/main/resources/application*.yml`, `backend/src/main/java/com/smartaid/platform/**`, `backend/src/test/java/com/smartaid/platform/**` *(except dedicated security/E2E test classes owned by Agent 5/6 once handed off)* | `docs/database/SCHEMA_AND_ER_CONTRACT.md`, `docs/api-contract/REST_API_CONTRACT.md`, `docs/realtime-events/WEBSOCKET_STOMP_CONTRACT.md`, `docs/notification-matrix/NOTIFICATION_ROUTING_MATRIX.md` |
| **AGENT 3** | Flutter Mobile Engineer | Citizen, Volunteer, EMS & Org Mobile UI, Maps, GPS, Local & Push Notifications, Sound/Vibration, Android APK | `mobile/pubspec.yaml`, `mobile/pubspec.lock`, `mobile/lib/**`, `mobile/android/**`, `mobile/ios/**`, `mobile/assets/**`, `mobile/test/**` | `docs/api-contract/REST_API_CONTRACT.md`, `docs/realtime-events/WEBSOCKET_STOMP_CONTRACT.md`, `docs/notification-matrix/NOTIFICATION_ROUTING_MATRIX.md` |
| **AGENT 4** | Angular Dashboard Engineer | ECC, Street Map (`Leaflet`/OSM), Realtime STOMP Client, Notification Inbox, 7 Role-Scoped Portals, Analytics, i18n/RTL, WCAG 2.1 AA | `web-dashboard/package.json`, `web-dashboard/package-lock.json`, `web-dashboard/angular.json`, `web-dashboard/tsconfig*.json`, `web-dashboard/src/**` | `docs/api-contract/REST_API_CONTRACT.md`, `docs/realtime-events/WEBSOCKET_STOMP_CONTRACT.md`, `docs/notification-matrix/NOTIFICATION_ROUTING_MATRIX.md` |
| **AGENT 5** | System Integration Engineer | Cross-tier REST/STOMP/Push contract verification, E2E test harness, backend/DB integration tests | `scripts/e2e/**`, `scripts/test-*.ps1`, `scripts/cleanup-e2e.ps1`, `scripts/verify-*.ps1`, `backend/src/test/java/com/smartaid/platform/integration/**`, `docs/integration/**` | `backend/src/main/**`, `mobile/lib/**`, `web-dashboard/src/**`, all contract docs |
| **AGENT 6** | QA, Security & Release Engineer | Security hardening validation, regression suites, performance checks, release APK verification, build & release docs | `backend/src/test/java/com/smartaid/platform/security/**`, `scripts/build-android-*.ps1`, `scripts/run-*.ps1`, `scripts/start-*.cmd`, `docs/testing/**`, `SmartAid-V2.apk` *(never overwrite `SmartAid-V1.apk`)* | Entire repository + all test outputs |

---

## 2. Granular Backend Package Ownership (Internal Guardrails)

Within `backend/src/main/java/com/smartaid/platform/`:
- **AGENT 2** exclusively owns all production Java packages:
  - `auth/`, `security/`, `admin/`, `audit/`
  - `incident/`, `triage/`, `volunteer/`, `ems/`, `disaster/`, `smarter/`, `resource/`, `map/`
  - `notification/`, `websocket/`
  - `healthcare/` (including decomposing `HealthcareService.java` into focused `BloodDonationService`, `PharmacyService`, `LaboratoryService`, `MedicalProviderService`, `MedicalDeliveryService`, `MedicalHandoverService`, plus switching controllers from returning raw JPA entities to DTOs)
  - `profile/`, `training/`, `analytics/`, `common/`, `config/`, `demo/`, `exception/`
- **AGENT 1** coordinates with **AGENT 2** whenever a new `@Entity` field or repository native PostGIS query is introduced, ensuring Flyway `V10__` DDL and Hibernate `ddl-auto: validate` match column types, nullability, and CHECK constraints 100%.
- **AGENT 5** owns `backend/src/test/java/com/smartaid/platform/integration/**` (Testcontainers / live-PostgreSQL integration tests and STOMP integration tests) and never modifies `backend/src/main/**`.
- **AGENT 6** owns `backend/src/test/java/com/smartaid/platform/security/**` (including fixing `@MockitoBean UserAccountRepository` in `SecurityRbacWebMvcTest.java` and adding organization-scoping negative RBAC tests) and never modifies `backend/src/main/**` without a formal defect ticket assigned back to AGENT 2.
- **Shared Read-Only Utility Scripts:** `scripts/view-database.ps1` and `scripts/use-backend-java.ps1` are read-only environment/inspection helpers shared across agents (only PA may modify if needed).

---

## 3. Granular Frontend & Mobile Ownership Guardrails

### Mobile (`mobile/`) — **AGENT 3**
- `mobile/lib/core/` (`config/`, `localization/`, `location/`, `network/`, `storage/`, `theme/`, plus new `notifications/` service for FCM + `flutter_local_notifications` + sound/vibration channels)
- `mobile/lib/features/` (`auth/`, `emergency/`, `incidents/`, `volunteer/`, `ems/`, `disaster/`, `healthcare/`, `map/`, `notifications/`, `offline/`, `profile/`, `resources/`, `training/`, `admin/`, `analytics/`, `home/`, `splash/`)
- `mobile/android/` (`AndroidManifest.xml` permissions/channels, `network_security_config.xml` scoped cleartext, `build.gradle.kts` `manifestPlaceholders` without hardcoded keys)
- **Constraint:** AGENT 3 must **never** touch `SmartAid-V1.apk` or `scripts/build-android-release.ps1` (owned by AGENT 6 for final release build).

### Web Dashboard (`web-dashboard/`) — **AGENT 4**
- `web-dashboard/src/app/core/` (`auth.service.ts`, `auth.interceptor.ts`, `ecc-api.service.ts`, `ecc.models.ts`, `i18n.ts`, plus new `realtime.service.ts`, `route-guards.ts`, `notification-store.ts`, `offline-error.helper.ts`)
- `web-dashboard/src/app/components/` (`spatial-map/`, `responder-dispatch/`, plus new shared `notification-drawer/`, `sos-alert-banner/`, `disaster-banner/`)
- `web-dashboard/src/app/portals/` (new dedicated route-guarded portals: `ecc/`, `ems/`, `hospital/`, `doctor/`, `pharmacy/`, `laboratory/`, `blood-bank/`, `admin/`, `analytics/`)
- **Constraint:** Preserve existing `SpatialMapComponent` & `ResponderDispatchPanelComponent` behaviors and tests (`22` passing Vitest specs) while upgrading map to Leaflet/OSM street tiles (with offline SVG fallback for headless Vitest/offline environments).

---

## 4. Protected & Do-Not-Touch Files

| Path | Protection Rule | Reason |
| :--- | :--- | :--- |
| `SmartAid-V1.apk` | **IMMUTABLE** | Workspace rule (`AGENTS.md` §2): Keep `SmartAid-V1.apk` untouched when building `SmartAid-V2.apk`. |
| `backend/src/main/resources/db/migration/V1__*.sql` .. `V9__map_disaster_persistence_and_spatial_alignment.sql` | **IMMUTABLE** | Already applied in live PostgreSQL (`smartaid`); editing them breaks Flyway checksum validation. |
| `.env` | **DO NOT COMMIT / DO NOT PRINT** | Contains local machine secrets (`DB_PASSWORD`, `JWT_SECRET`, API keys). Only `.env.example` may be documented. |
| `docs/implementation/*`, `docs/CODE_AUDIT.md`, `docs/TECHNICAL_CONTRACTS.md`, `docs/agent/*`, `docs/architecture/phase0-audit-angular.md` | **PRESERVE AS HISTORICAL SNAPSHOTS** | Preserved untouched per Phase 1 instruction; canonical contracts live in `docs/database/`, `docs/api-contract/`, `docs/realtime-events/`, `docs/notification-matrix/`, and `docs/architecture/{BASELINE_AUDIT_REPORT,FILE_OWNERSHIP_MATRIX,PROJECT_BOARD}.md`. |

---

## 5. Parallel Execution & Handoff Protocol

1. **Sequential Gate (Phase 1 -> Phase 2):** AGENT 1 (`V10` Flyway migration) starts immediately after Principal Architect signs off `SCHEMA_AND_ER_CONTRACT.md`.
2. **Parallel Track A (Phase 3 + Phase 4 Backend):** Once AGENT 1 verifies `V10` applies cleanly on PostgreSQL 18 without breaking V1–V9, AGENT 2 implements Backend Notification Outbox/WebSocket/FCM + Emergency/Map/Healthcare APIs.
3. **Parallel Track B (Phase 5 & Phase 6 Clients):** Once AGENT 2 exposes/verifies DTOs and endpoints matching `REST_API_CONTRACT.md` and `WEBSOCKET_STOMP_CONTRACT.md`, **AGENT 3 (Flutter)** and **AGENT 4 (Angular)** execute in parallel on their isolated directories (`mobile/` and `web-dashboard/`).
4. **Integration & QA Gate (Phase 8 -> Phase 10):** AGENT 5 executes cross-tier E2E validation (`scripts/test-e2e-all-tiers.ps1` + WebSocket/Notification tests); AGENT 6 runs security/regression audits, verifies `SmartAid-V2.apk` build (`SmartAid-V1.apk` untouched), and authors `docs/testing/`.
