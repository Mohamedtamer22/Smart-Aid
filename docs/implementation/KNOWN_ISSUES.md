# Known issues (Phase 0)

Repo snapshot: `main` at `17eb39a`, December 2, 2026. "PR #26" = pull request from branch `fixes/smartaid-review`, closed without merging on Dec 2, 2026; the branch still exists with the fixes, so `main` remains affected by everything marked "Fixed in PR #26". Issue numbers refer to this repository's live issue tracker; several findings have no tracker entry and are tracked here only.

| ID | Severity | Finding | Evidence | Tracker | Status |
|---|---|---|---|---|---|
| A1 | High | `NotificationService.broadcast` writes to a hard-coded user id with no `users` row; FK fails at commit, so disaster activate/deactivate throws after the in-memory flag already changed | `NotificationService.java`, V1 line ~214, `DisasterService.java` | none | Fixed in PR #26 (mock-tested only, not against PostgreSQL) |
| A2 | High | Disaster mode state (active, type, level, area) lives in instance fields: lost on restart, diverges across instances; `activate()` flips the flag before commit | `DisasterService.java` | none | Open; needs a table |
| A3 | Medium | Incident WebSocket event is published inside the transaction; a rollback leaves clients with a state that never existed | `IncidentService.transition` | #24 | Fixed in PR #26 (compiles; no test) |
| A4 | Medium | Only `EMERGENCY_ALERT` is ever emitted; enum values for assignment/hospital events exist but nothing creates them; no delivery tracking or push | grep of notification creation sites | none | Partly fixed in PR #26 (`STATUS_CHANGED` to reporter); full fan-out and outbox planned, see `contracts/NOTIFICATION_ROUTING.md` |
| A5 | High | Auth rate limiter bypassable via spoofed `X-Forwarded-For`; unbounded bucket map; no per-IP cap | `AuthRateLimitFilter.java` | none | Fixed in PR #26 (2 new tests pass) |
| A6 | Medium | JWT remains valid for deleted/disabled users until expiry | `JwtAuthenticationFilter.java` | none | Fixed in PR #26 (compiles; no integration test) |
| A7 | Medium | Default CORS allows `*` and a LAN wildcard; access tokens lived 24h | `application.yml` | #12, related #8 | Fixed in PR #26: 60 min default, no wildcard |
| A8 | Low | Mobile logs the user out on any refresh network error | `mobile/lib/core/network/api_client.dart` | #17 | Fixed in PR #26 source, NOT compiled |
| A9 | Low | Mobile default API URL was one developer's LAN IP; emulator `10.0.2.2` rejected | `mobile/lib/core/config/app_config.dart` | #21 | Fixed in PR #26 source, NOT compiled |
| A10 | Low | pom said Java 17 while README said 21; BCrypt strength doc mismatch | `pom.xml`, `docs/SECURITY_REVIEW.md` | none | Fixed in PR #26 |
| A11 | Info | 13 healthcare read endpoints (and some others) have no `@PreAuthorize`: any authenticated user, including citizens, can read them. Possibly intended as a public directory; needs a product decision | `API_ENDPOINTS_GENERATED.md` | none | Open |
| A12 | Info | `Idempotency-Key` on `POST /api/incidents` is optional; a retry without it can create duplicates | `IncidentService.createManual` | none | Open |
| A13 | Info | Build outputs and APKs tracked via Git LFS; LFS pointers in `backend/target` break a fresh `mvn test` until the folder is deleted; no CI | first test run | #1, #10, #13 | Open (needs history cleanup) |
| A14 | Info | ETA is straight-line distance at a fixed speed; no road network or traffic | scoring/ETA code | #14 | Open |
| A15 | Info | Test depth: backend tests are mock-only (no Spring context, no DB); Angular has 4 unit tests; E2E never really run | test sources | #9, #15 | Open |
| A16 | Info | `HealthcareService` is 565 lines with 37 files in the healthcare package; refactor into focused services | healthcare package | #7 | Open |
| A17 | Info | Overlapping audit/status docs contradict each other (`api-contract.md` is stale vs the code) | docs folder | #5, #6 | Partly addressed by this `docs/implementation/` set |
| A18 | Info | Demo credentials and helper scripts (`run-online.*`) need a secrets review | scripts | #3 | Open |
| A19 | Info | No LICENSE file; repo About/topics empty | repo metadata | #2 | Open |
