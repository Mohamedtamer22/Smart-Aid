# Smart Aid — Final Laptop QA Report

**Date:** 2026-12-05
**Executed from:** `D:\hamo\Projects\SmartAid`

| Area | Command / evidence | Result |
|---|---|---|
| Angular tests | `npm test -- --watch=false` in `web-dashboard` | 6 files, **25/25 passed** |
| Angular production build | `npm run build` in `web-dashboard` | Succeeded; output exists at `web-dashboard/dist/web-dashboard` |
| Flutter dependencies | `flutter pub get` in `mobile` | Completed; lockfile constraints preserved (39 newer incompatible package versions were not applied) |
| Flutter analysis | `flutter analyze` | **No issues found** |
| Flutter tests | `FLUTTER_TEST=true; flutter test` | **97/97 passed** |
| Initial backend run | `mvnw.cmd clean test` under Java 21 | 102 executed; 0 assertion failures; 5 integration-context errors; 0 skipped |
| Backend database target | Integration-test dynamic property | Guarded to `jdbc:postgresql://127.0.0.1:5432/smartaid_test` only |
| Fresh Android release build | `flutter clean`; `flutter pub get`; `flutter build apk --release ...` | Succeeded after generated cache cleanup |

## Backend integration limitation

The five errors were all in the two PostgreSQL-backed integration classes: 3 in `HealthcareWorkflowsPostgresIntegrationTest` and 2 in `PostgresOutboxAndStompIntegrationTest`. Their root cause was `Connection to 127.0.0.1:5432 refused` during Flyway initialization, before workflow assertions executed.

The existing `postgresql-x64-18` service was found stopped. Starting it was attempted, but Windows denied service-control access for the current account; therefore port 5432 remained closed. No database was reset, dropped, truncated, migrated manually, or pointed at the live `smartaid` database. This is an environment-permission blocker, not a passing backend-integration claim.

## Warnings and manual validation limits

- Angular build warnings: initial bundle is 738.76 kB, 238.76 kB above the 500 kB budget; `leaflet` is a CommonJS optimization bailout. Both are non-fatal.
- Android compilation produced three non-fatal third-party `geolocator_android` Java deprecation/source-level warnings.
- No physical device and no local AVD were available. APK installation, foreground/background visual notification behavior, and device location permissions remain pending.
- No external FCM credentials, real Maps key, live routing provider, or healthcare-provider feed was configured; those integrations are not claimed as live-tested.

## Cross-system evidence available

The committed delivery adds durable inbox reconciliation after real-time reconnect, duplicate-event suppression, notification action routing in the actively booted Angular dashboard, and tests for those behaviors. Historical guarded PostgreSQL REST/STOMP/outbox evidence is preserved in `verified-delivery-2026-12-04`; rerunning that database-dependent evidence on this laptop requires the local PostgreSQL test service to be available.
