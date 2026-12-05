# Smart Aid Workspace Engineering Rules

## 1. Database & Architecture Preservation
- PostgreSQL 18 (`smartaid` on `127.0.0.1:5432`) is the system of record; never run `DROP`, `TRUNCATE`, or destructive data resets.
- Keep schema evolution forward-only in Flyway (`backend/src/main/resources/db/migration/`).
- Preserve the native single-machine architecture (Spring Boot + PostgreSQL/PostGIS + Angular + Flutter); do not introduce Docker or Firebase as system of record.
- Frame Smart Aid strictly as a safety-aware research prototype, never a certified medical device, diagnostic engine, or replacement for official emergency numbers (`123` / `911`).

## 2. Backend-Client Sync & Error Transparency
- Never swallow connection errors (`status === 0`, `502`, `504`) into silent empty arrays `[]` on the Angular ECC dashboard or Flutter client; display an explicit backend-offline/sync banner so operators never confuse a stopped API server with wiped database data.
- Keep `SmartAid-V1.apk` untouched when building `SmartAid-V2.apk`.

## 3. Flutter Location, Maps & Test Determinism
- `userLocationProvider` exposes `AsyncValue<LocationResult>`; always unwrap `result.position` before reading `.latitude`, `.longitude`, or `.accuracy`.
- Gate real `Geolocator` timers/streams when `Platform.environment.containsKey('FLUTTER_TEST')` is true so `tester.pumpAndSettle()` does not time out in widget tests.
- Configure `GOOGLE_MAPS_API_KEY` only via `--dart-define=GOOGLE_MAPS_API_KEY=...` and Android Gradle `manifestPlaceholders`; never hardcode or commit API keys, and do not enable paid Routes/Directions/Places/ETA APIs without explicit request.

## 4. Windows Shell Execution Discipline
- Never place PowerShell `$variables` inside double-quoted `powershell -Command "..."` invocations; prefer `.ps1` scripts via `-File`, `cmd /c`, or literal paths.
- Avoid inline `curl` JSON quoting inside PowerShell command strings; pass JSON via files, PowerShell `Invoke-RestMethod`, or Node `fetch`.
- Keep pure tests sandboxed when offline, and isolate network/loopback/Gradle commands that require local sockets (`127.0.0.1:5432`, `8080`, `4200`) or SDK resolution.
