# Set Up and Run Smart Aid

Smart Aid is a native development prototype consisting of a Flutter mobile client, Angular Emergency Command Center, Spring Boot API, and PostgreSQL/PostGIS database. It is not an official emergency dispatch service or a medical device.

> [!IMPORTANT]
> Use fictional demonstration data only. Do not store real patient or emergency records in this local project. Do not expose the development API to the public internet.

## 1. Current prerequisites

| Tool | Required configuration |
|---|---|
| Operating system | Windows 10/11 is the primary documented workflow |
| Java | JDK 21 or later |
| Backend | Spring Boot 3.5.7; Java 21 compiler target |
| Database | PostgreSQL 18 with PostGIS and pgcrypto |
| Schema | Flyway migrations V1–V10 |
| Mobile | Flutter 3.44.8 / Dart 3.12.2 toolchain |
| Mobile maps | `flutter_map` + `latlong2` + OpenStreetMap tiles |
| Web | Node.js, npm, Angular 21 |
| Version control | Git and Git LFS |

The repository contains large Git LFS objects, including APKs and generated build artifacts. A full clone can require several gigabytes.

## 2. Clone the repository

```powershell
git lfs install
git clone https://github.com/Mohamedtamer22/Smart-Aid.git
cd Smart-Aid
git lfs pull
```

## 3. Create the local database

1. Open `database/bootstrap.sql`.
2. Replace its example password with a strong, unique local password.
3. Execute the script in pgAdmin Query Tool while connected as a PostgreSQL administrator.
4. Verify that the `smartaid` database and `smartaid_user` role exist.
5. Verify the PostGIS and pgcrypto extensions are available.

Flyway applies the versioned schema migrations when the backend starts. Do not manually change the schema to bypass migration history.

The supplied Windows PostgreSQL launcher expects PostgreSQL 18 under `C:\Program Files\PostgreSQL\18`. If PostgreSQL is installed elsewhere, start the correct PostgreSQL 18 service manually or adjust the local launcher path before using the one-click launcher.

## 4. Configure the local environment

Create the local environment file:

```powershell
Copy-Item .env.example .env
```

Set at least:

- `DB_PASSWORD`: the same password configured in `database/bootstrap.sql`.
- `JWT_SECRET`: a cryptographically random secret of at least 32 bytes.
- `CORS_ALLOWED_ORIGINS`: add the trusted Angular origin when accessing the dashboard over a LAN.

Keep `.env` local and never commit it. Optional legacy integration placeholders in `.env.example` are not required by the current OpenStreetMap mobile map.

## 5. Start the complete local stack

From the repository root:

```powershell
.\scripts\run-all.ps1
```

Or double-click `START_SMART_AID.bat`.

The unified launcher checks or starts PostgreSQL, starts the Spring Boot API, waits for the API health endpoint, and launches the Angular dashboard. The launcher starts the fictional demo scenario for local presentation use.

Default addresses:

| Service | Address |
|---|---|
| Angular Emergency Command Center | http://localhost:4200 |
| Backend health | http://localhost:8080/actuator/health |
| Swagger / OpenAPI | http://localhost:8080/swagger-ui/index.html |
| Backend API | http://localhost:8080 |

Keep the launcher terminals/processes running while using the applications.

## 6. Manual startup (alternative)

Use separate PowerShell terminals from the repository root.

### Backend

```powershell
. .\scripts\use-backend-java.ps1
$env:SMARTAID_DEMO_SEED = 'true'
$env:SMARTAID_TOMCAT_NIO2 = 'true'
Set-Location .\backend
.\mvnw.cmd spring-boot:run
```

### Angular dashboard

```powershell
Set-Location .\web-dashboard
npm ci
npm start -- --host 0.0.0.0 --port 4200
```

Open http://localhost:4200.

### Flutter mobile application

```powershell
Set-Location .\mobile
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
```

Choose the API address for the target:

| Target | API base URL |
|---|---|
| Android Emulator | `http://10.0.2.2:8080` |
| Windows / local browser | `http://localhost:8080` |
| Physical Android phone | `http://YOUR_PC_LAN_IP:8080` |

For a physical phone, connect it and the development computer to the same trusted Wi-Fi network, use the computer's reachable IPv4 address, and allow the required local development traffic through Windows Firewall. Add the dashboard's LAN origin to `CORS_ALLOWED_ORIGINS` when opening Angular from another device. Do not expose the development API to the public internet.

The mobile app also provides a server-configuration control for changing its API base URL at runtime.

## 7. Maps and API keys

The current mobile code uses `flutter_map` and OpenStreetMap's standard raster tile endpoint. A Google Maps API key is **not required** for this map implementation.

Map tiles need internet access. Keep visible OpenStreetMap contributor attribution, respect caching headers, and do not bulk-download or prefetch tiles from the standard OSM tile server. See [OpenStreetMap integration and tile policy](openstreetmap-integration.md).

The previous Google Maps integration guide is retained as historical reference only; do not use its old Google Maps key instructions for the current mobile code.

## 8. Build the Android APK

From the repository root:

```powershell
.\scripts\build-android-release.ps1 -ApiUrl http://YOUR_PC_LAN_IP:8080
```

The helper builds the Flutter release-mode APK and copies it to `SmartAid-V2.apk` in the repository root. It accepts `-ApiUrl`; it does not accept the retired `-GoogleMapsApiKey` parameter.

The currently recorded artifact is debug-signed for local demonstration. It is not approved for production distribution. A private release keystore and physical-device installation/launch verification are required before external distribution.

## 9. Demo data

The launcher opts into fictional local demonstration data. For the available local demo personas and a safe presentation sequence, see [Demo Runbook](demo-runbook.md).

Never present demo incidents, responder availability, hospital capacity, or resource records as verified live emergency-service information.

## 10. Quality checks

Run checks from their project directories:

**Backend**

```powershell
Set-Location .\backend
.\mvnw.cmd test
```

**Flutter**

```powershell
Set-Location .\mobile
flutter analyze
flutter test
```

**Angular**

```powershell
Set-Location .\web-dashboard
npm ci
npm test -- --watch=false
npm run build
```

**Four-tier harness dry run (from repository root)**

```powershell
.\scripts\test-e2e-all-tiers.ps1 -DryRun
```

A dry run validates the harness path; it is not a live full-stack end-to-end execution.

For the dated primary-laptop test results and environment limitations, see [Final Laptop QA Report](implementation/FINAL_LAPTOP_QA_REPORT.md) and [Final Laptop Integration Report](implementation/FINAL_LAPTOP_INTEGRATION_REPORT.md).
