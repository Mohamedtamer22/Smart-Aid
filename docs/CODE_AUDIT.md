# Smart Aid code audit (from reading the source)

Status legend: **VERIFIED-RUN** = I executed it. **READ-ONLY** = concluded from reading code, not executed. Repo snapshot: commit 17eb39a (main), reviewed Dec 2, 2026.

## What was actually run
| Check | Result |
|---|---|
| Backend `mvn test`, JDK 21.0.13 + Maven 3.9.9 | 35/35 pass before changes; 39/39 after (VERIFIED-RUN). Tests use mocks, no database. |
| Angular `npm ci`, `npm test`, `npm run build` (Node 22) | 4 tests pass (README says 2), production build OK (VERIFIED-RUN) |
| Flutter `analyze` / `test` / APK | NOT run: Flutter and Dart are not installed here |
| Spring context boot, Flyway against PostgreSQL/PostGIS, E2E | NOT run: no database available |

## Architecture as built
Modular monolith, package `com.smartaid.platform`: admin, analytics, audit, auth, config, demo, disaster, ems, exception, healthcare, incident, notification, profile, resource, security, smarter, training, triage, volunteer, websocket. 117 REST endpoints found by script (`docs/API_ENDPOINTS_GENERATED.md`), 44 tables across Flyway V1-V8 (V9 added in the patch), STOMP broker on `/topic`. Controllers use DTOs. Authorization is a mix of `@PreAuthorize` and checks inside services.

## Findings
| ID | Severity | Finding | Evidence | Status in patch |
|---|---|---|---|---|
| A1 | High | `NotificationService.broadcast` inserts one row for user id `00000000-...`, which has no row in `users`; `notifications.user_id` is a foreign key. Disaster activate/deactivate call it inside `@Transactional`, so the insert should fail when JPA flushes at commit, which is after the method's own try/catch. Expected effect: activating or deactivating disaster mode throws and rolls back, while the in-memory flag has already changed. Nobody receives the broadcast. | `NotificationService.java`, `V1__initial_schema.sql` line 214, `DisasterService.java` lines 58-90 | Fixed (READ-ONLY reasoning, unit-tested with mocks only, not against PostgreSQL) |
| A2 | High | `DisasterService` keeps `active`, type, level and area in instance fields. State is lost on restart and differs per instance. `activate()` sets `active = true` before the transaction commits. | `DisasterService.java` | Not fixed, needs a table (see roadmap) |
| A3 | Medium | `IncidentService.transition` sends the WebSocket message inside the transaction, so a rollback leaves clients with a state that never existed. | `IncidentService.java` | Fixed (compiles; no test) |
| A4 | Medium | Only one notification type is ever created (`EMERGENCY_ALERT` to the reporter). No notification on status change, assignment or to EMS. | grep of `notifications.create` | Partly fixed: reporter now gets `STATUS_CHANGED` when someone else changes status |
| A5 | High | Rate limiter bypass through `X-Forwarded-For`, unbounded bucket map, no per-IP cap | `AuthRateLimitFilter.java` | Fixed, 2 new tests pass |
| A6 | Medium | JWT filter accepted tokens of deleted or disabled users for the whole token lifetime | `JwtAuthenticationFilter.java` | Fixed (compiles; no integration test) |
| A7 | Medium | Default CORS had `*` and a LAN wildcard; access tokens lived 24h | `application.yml` | Fixed: default 60 min, no wildcard |
| A8 | Medium | Mobile logs the user out on any refresh network error | `api_client.dart` | Fixed in source, NOT compiled |
| A9 | Low | Mobile default API URL was one developer's LAN IP; `10.0.2.2` was rejected | `app_config.dart` | Fixed in source, NOT compiled |
| A10 | Low | pom Java 17 vs README Java 21; BCrypt strength doc mismatch | `pom.xml`, `SECURITY_REVIEW.md` | Fixed |
| A11 | Info | 13 healthcare read endpoints, plus several others, have no `@PreAuthorize`: any logged-in user, including citizens, can read them. Probably intended for a directory, confirm. | `API_ENDPOINTS_GENERATED.md` | Not changed |
| A12 | Info | Idempotency key is optional on `POST /api/incidents`; without it a retry can create duplicates. | `IncidentService.createManual` | Not changed |
| A13 | Info | Build outputs are tracked via LFS. With LFS pointer files in `backend/target`, the first `mvn test` failed with a Mockito plugin error until the folder was deleted. | my first test run | Not changed (needs history cleanup) |

## Design pattern notes
Present: layered controller/service/repository, DTO boundary, enum state machines with `allowedNext()`, pessimistic locking and advisory locks for idempotency, request-wrapper filter. Missing or weak: ETA and scoring are hardcoded rather than strategies; notifications are called imperatively from services (domain events would decouple them); disaster mode is stateful singleton.

## Roadmap not done
1. Table-backed disaster mode (A2). 2. Notification fan-out to nearby verified volunteers and EMS on incident creation. 3. Spring Boot integration tests with Testcontainers PostgreSQL/PostGIS. 4. CI workflow. 5. Flutter tests for the refresh interceptor. 6. Refresh `docs/api-contract.md` from the endpoint table.
