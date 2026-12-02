# Smart Aid — Phase 0 Baseline & Implementation Audit

**Audit Timestamp:** 2026-11-28  
**Repository:** `d:\hamo\Projects\SmartAid` (Branch `main`, HEAD `17eb39a`)  
**Native Single-Machine Architecture:** Spring Boot 3.5.7 + PostgreSQL 18 / PostGIS + Flyway V1–V9 + Angular 21 + Flutter (`google_maps_flutter`)

---

## 1. Documentation & Toolchain Reconciliations

Inspecting the repository surfaced several stale claims and inconsistencies across pre-existing documentation:

| Area | Stale / Conflicting Docs Finding | Ground-Truth Source Evidence | Resolution |
| :--- | :--- | :--- | :--- |
| **Java Compiler vs Runtime** | `docs/current-state.md`, `SETUP_AND_RUN.md`, and `.env.example` alternately cited Java 17, Java 21+, or Java 25. | `backend/pom.xml` sets `<java.version>17</java.version>` with `<release>17</release>`. `scripts/use-backend-java.ps1` discovers installed JDK 21+ (`openjdk 21.0.12.1` present on host). Tests pass on both JDK 17 and JDK 21. | Preserved bytecode release `17` in `pom.xml` while documenting JDK 21 LTS runtime compatibility cleanly in `.env.example` and docs. |
| **Test Counts in Historical Reports** | `SETUP_AND_RUN.md` listed `20` backend / `12` Flutter tests (V1); `README.md` / `Implementation_Verification_Report_V2.md` listed `35` backend / `62` Flutter / `2` Angular / `276` dry-run E2E stages (2026-11-18). | Current upgraded codebase runs **61 JUnit/WebMvc tests** in `backend/`, **95 Flutter tests** in `mobile/`, **22 Vitest specs** across 5 files in `web-dashboard/`, and **164 canonical opaque-box E2E cases** across Tiers 1–4 (`scripts/test-e2e-all-tiers.ps1`). | Updated verification matrices and `README.md` with current reproducible counts and dates. |
| **Google Maps Migration** | `README.md` and `final_report.md` listed `flutter_map` + `latlong2` (OpenStreetMap). | `mobile/pubspec.yaml` now uses official `google_maps_flutter: ^2.10.0`; `flutter_map` and `latlong2` removed; `SmartAidMapView` and `LiveMapPage` wired to `GET /api/map/feed` and `android/app/build.gradle.kts` `--dart-define=GOOGLE_MAPS_API_KEY=...`. | Published `docs/google-maps-integration.md` and synced `README.md` & `SETUP_AND_RUN.md`. |
| **Flyway Migration Version** | `README.md` & `current-state.md` stopped at V7/V8. | Added `V9__map_disaster_persistence_and_spatial_alignment.sql` (idempotent `disaster_mode_state`, triage tag columns on `incidents`, PostGIS `GEOGRAPHY(POINT, 4326)` + triggers on V8 healthcare tables). `V1`–`V8` checksums preserved untouched. | Synced `docs/database-design.md` and audit matrices through V9. |
| **Release APK Script Bug** | `scripts/build-android-release.ps1` and `build-android-debug.ps1` overwrote `SmartAid-V1.apk` and omitted `--dart-define=GOOGLE_MAPS_API_KEY`. | Fixed both scripts to forward `GOOGLE_MAPS_API_KEY` cleanly and update only `SmartAid-V2.apk` while keeping `SmartAid-V1.apk` untouched. | Verified directly in `scripts/`. |
| **Generated Build Artifacts in Git/LFS** | `.gitignore` ignores `**/build/` and `**/target/`, yet `.gitattributes` and historical Git history tracked `backend/target/**`, `mobile/build/**`, `mobile/.dart_tool/**`, `SmartAid-V1.apk`, and `SmartAid-V2.apk` via Git LFS (`git ls-files`). | Documented transparently here without running destructive resets against existing local artifacts or user APKs. | Left existing APKs and local data safe; future repo cleanup can untrack `backend/target/` & `mobile/build/` explicitly via `git rm -r --cached`. |
| **Unverified Legacy Claims** | Earlier docs referenced `"40% faster"` or `"85% triage accuracy"` before ISEF cleanup. | Purged across codebase; `TriageService` is strictly deterministic rule-based decision support, `AnalyticsService` separates DB-derived metrics from `LOCAL_SANDBOX` baseline data (`DEMO •`), and Smart Fall & Accident Detection remains `FUTURE WORK ONLY`. | Enforced R5 safety framing across backend, Angular (`EN`/`AR`), Flutter, and docs. |

---

## 2. Architecture & Security Posture Summary

- **Backend (`backend/`)**: 24 controllers exposing **121 REST endpoints** plus authenticated STOMP `/ws` and Actuator health/info; Flyway V1–V9 with Hibernate `ddl-auto: validate`; pessimistic row locking on both `Incident` and `VolunteerProfile` (`findByIdForUpdate`, sorted UUID lock ordering to prevent deadlocks); `Idempotency-Key` advisory locks + payload SHA-256 fingerprinting; Bean Validation bounds (`@DecimalMin`/`@DecimalMax`/`@Min`/`@Max`/`@Size`) and `@NotNull` list element enforcement on multi-responder assignment; structured HTTP `400/401/403/404/405/409/415` error JSON via `GlobalExceptionHandler`.
- **Web Dashboard (`web-dashboard/`)**: Angular 21 standalone SPA with 9-role ECC & portals, live 5s polling + explicit offline error banner (never swallowing connection failures into empty `[]`), `SpatialMapComponent` (5-layer interactive plot, bounded pan/zoom, keyboard navigation, Escape drawer focus restoration, 44px+ tap targets), `ResponderDispatchPanelComponent` (up to 3 responders with slot clamping), full EN (`LTR`) / AR (`RTL`) toggle + Arabic R5 safety banner.
- **Mobile (`mobile/`)**: Flutter 3.44.8 / Dart 3.12.2 + Riverpod + Dio + `flutter_secure_storage` + `geolocator` + `google_maps_flutter: ^2.10.0`. Explicit `LocationResult` state machine, multi-responder UI, offline SOS queue + cached bilingual first-aid guides with unambiguous non-delivered banner, bilingual EN (`LTR`) / AR (`RTL`), and environment-injected Maps API key placeholder.
- **Database (`PostgreSQL 18 + PostGIS`)**: Native instance on `127.0.0.1:5432`, 46+ tables/spatial catalog intact, existing 25 users, 637+ audit logs, 31+ incidents, 78 AEDs, 3 hospitals, 3 ambulances preserved.
- **`google-antigravity-sdk` Applicability Check**: Evaluated and intentionally **not added** to runtime dependencies — Smart Aid is a Java Spring Boot + Flutter + Angular + PostgreSQL system, not a Python ADK/agent workflow app.
