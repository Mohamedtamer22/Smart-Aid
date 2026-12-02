# Baseline audit (Phase 0)

Repo snapshot: commit `17eb39a` (`main`), audited December 2, 2026.
Status legend: **VERIFIED-RUN** = executed by the auditor, output observed. **READ-ONLY** = concluded from reading source, not executed.

## What was actually run

| Check | Result |
|---|---|
| Backend `mvn test`, JDK 21.0.13 + Maven 3.9.9, at `17eb39a` | 35/35 pass (VERIFIED-RUN). Tests are mock-based: no Spring context, no database. |
| Angular `npm ci`, `npm test`, `npm run build` (Node 22) | 4 tests pass (README says 2), production build OK (VERIFIED-RUN) |
| Flyway migrations V1-V8 applied in order with `psql` to PostgreSQL 16.10 + PostGIS (conda-forge), fresh database with `postgis` + `pgcrypto` extensions | All 8 apply clean; 44 application tables created (VERIFIED-RUN) |
| Flutter `analyze` / `test` / APK build | NOT run: Flutter/Dart not available in the audit environment |
| Spring context boot, full Flyway via Spring, E2E, FCM push | NOT run |

Note: an earlier claim (in the review report) that planned endpoints were missing was wrong. The code has ~117 endpoints; it is `docs/api-contract.md` that is stale. See `API_ENDPOINTS_GENERATED.md` next to this file.

## Architecture as built

Modular monolith, package `com.smartaid.platform`: admin, analytics, audit, auth, config, demo, disaster, ems, exception, healthcare, incident, notification, profile, resource, security, smarter, training, triage, volunteer, websocket.

- 117 REST endpoint mappings counted in source (see `API_ENDPOINTS_GENERATED.md`).
- 44 application tables across Flyway V1-V8 (verified list in `contracts/DATABASE_CONTRACT.md`).
- 9 seeded roles: USER, VOLUNTEER, EMS, ADMIN, HOSPITAL, PHARMACIST, LAB_STAFF, BLOOD_BANK_STAFF, DOCTOR.
- STOMP WebSocket on `/ws`, broker prefix `/topic`, per-incident authorization.
- Authorization is a mix of `@PreAuthorize` and in-service checks (matrix in `contracts/ROLE_PERMISSION_MATRIX.md`).

## Top findings (full list: KNOWN_ISSUES.md)

PR #26 below means the pull request from branch `fixes/smartaid-review`, which was closed without merging on Dec 2, 2026. The branch still exists with the fixes, but `main` remains affected by every finding marked "Fixed in PR #26".

| ID | Severity | Finding | Status |
|---|---|---|---|
| A1 | High | Disaster broadcast inserts a notification for a hard-coded user id with no `users` row; the FK fails at commit, so disaster activate/deactivate throws after the in-memory flag already changed | Fixed in PR #26 (mock-tested only) |
| A2 | High | Disaster mode state lives in memory: lost on restart, diverges across instances | Open (#23) |
| A5 | High | Auth rate limiter bypassable via `X-Forwarded-For`, unbounded bucket map | Fixed in PR #26 |
| A6 | Medium | JWT stays valid for deleted/disabled users until expiry | Fixed in PR #26 |
| A7 | Medium | Default CORS wildcard + 24h access tokens | Fixed in PR #26 |
| A4 | Medium | Only one notification type is ever emitted; no fan-out, no delivery tracking, no push | Partly fixed in PR #26; outbox design in `contracts/NOTIFICATION_ROUTING.md` |

## Design pattern notes

Present: layered controller/service/repository, DTO boundary, enum state machines with `allowedNext()`, pessimistic and advisory locks for idempotency, request-wrapper filter.
Missing or weak: imperative notification calls from services (no domain events / outbox), hardcoded ETA and scoring, stateful singleton disaster mode, no CI, build outputs tracked in Git LFS.
