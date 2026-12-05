# Run Smart Aid from Zero on Windows

This guide prepares a local, native Windows development environment. Smart Aid is a research prototype; use fictional demo data only.

## 1. Install prerequisites

Install:

- Java JDK 21 or later
- PostgreSQL 18 with PostGIS
- Flutter 3.44.8 / Dart 3.12.2 toolchain
- Android Studio and Android SDK (for Android builds)
- Node.js and npm (for Angular)
- Git and Git LFS

Check the Flutter toolchain:

```powershell
flutter doctor
```

Resolve the required Android SDK licenses and components reported by Flutter Doctor before building for Android.

## 2. Clone the repository

```powershell
git lfs install
git clone https://github.com/Mohamedtamer22/Smart-Aid.git
cd Smart-Aid
git lfs pull
```

## 3. Create PostgreSQL database

1. Open [database/bootstrap.sql](../database/bootstrap.sql).
2. Replace the placeholder password with a strong local-only password.
3. Run the full script in pgAdmin Query Tool as a PostgreSQL administrator.
4. Confirm that `smartaid`, `smartaid_user`, PostGIS, and pgcrypto were created.

Flyway applies migrations V1–V10 when the backend starts. Do not edit the schema manually to skip migrations.

## 4. Configure environment

```powershell
Copy-Item .env.example .env
```

Set `DB_PASSWORD` to the same password used in the bootstrap script and set `JWT_SECRET` to a cryptographically random value of at least 32 bytes. Keep `.env` private and out of Git.

For physical-device or LAN dashboard use, configure `CORS_ALLOWED_ORIGINS` for the exact trusted web origin. Do not expose the local API directly to the public internet.

## 5. Start PostgreSQL and backend

The one-click launcher is the simplest route. From the repository root:

```powershell
.\scripts\run-all.ps1
```

Or double-click [START_SMART_AID.bat](../START_SMART_AID.bat).

This launcher uses the PostgreSQL 18 helper, starts Spring Boot with fictional demo seeding, waits for API health, and launches the Angular dashboard. The PostgreSQL helper expects the standard Windows path `C:\Program Files\PostgreSQL\18`; start PostgreSQL manually if your installation uses another path.

Confirm:

- Health: http://localhost:8080/actuator/health
- API documentation: http://localhost:8080/swagger-ui/index.html
- Web dashboard: http://localhost:4200

## 6. Run Flutter on a device

Open another PowerShell terminal:

```powershell
Set-Location .\mobile
flutter pub get
```

Select the API address for the device:

| Target | Run command |
|---|---|
| Android Emulator | `flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080` |
| Windows / local browser | `flutter run --dart-define=API_BASE_URL=http://localhost:8080` |
| Physical Android phone | `flutter run --dart-define=API_BASE_URL=http://YOUR_PC_LAN_IP:8080` |

A physical phone and PC must be on the same trusted network. Use the PC's reachable LAN IPv4 address and permit the local development connection through Windows Firewall.

The current map dependency is `flutter_map` with OpenStreetMap tiles. A Google Maps API key is not required. See [OpenStreetMap integration](openstreetmap-integration.md) for attribution, caching, and tile-use boundaries.

## 7. Run the web dashboard manually (optional)

If you did not use the unified launcher, start the Angular app:

```powershell
Set-Location .\web-dashboard
npm ci
npm start -- --host 0.0.0.0 --port 4200
```

Open http://localhost:4200.

## 8. Demo data and safety

The local launcher opts into fictional demo seed data. The accounts and records are for controlled presentations only. See [demo-runbook.md](demo-runbook.md) for the demo workflow.

Do not use the prototype for a real emergency or medical decision. It does not dispatch official emergency services, provide a validated diagnosis, guarantee responder acceptance, or verify live hospital capacity.

## 9. Build APK and run checks

Build the Android demonstration APK from the repository root:

```powershell
.\scripts\build-android-release.ps1 -ApiUrl http://YOUR_PC_LAN_IP:8080
```

The helper copies the resulting APK to `SmartAid-V2.apk` at the repository root. The current recorded APK is debug-signed and is not production-distribution ready.

Run local checks:

```powershell
Set-Location .\backend
.\mvnw.cmd test

Set-Location ..\mobile
flutter analyze
flutter test

Set-Location ..\web-dashboard
npm ci
npm test -- --watch=false
npm run build
```

Use [Final Laptop QA Report](implementation/FINAL_LAPTOP_QA_REPORT.md) for the latest dated results and explicitly recorded limitations. PostgreSQL-backed integration tests must target the isolated `smartaid_test` database, never the live `smartaid` database.
