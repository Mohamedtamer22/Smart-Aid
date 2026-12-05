# Set Up and Run Smart Aid

Smart Aid is an integrated emergency-response and healthcare-coordination research prototype (never a certified medical device or a replacement for official emergency numbers `123` / `911`).

---

## 1. System Requirements & Architecture

- **Operating System:** Windows 10/11 (native workflow primary target), Linux, or macOS (desktop/web; Android APK requires Android SDK, iOS build requires macOS + Xcode).
- **Backend:** Java 21 LTS (compiling Java 17 bytecode via Maven Wrapper `./mvnw` or `.\mvnw.cmd`). Use `.\scripts\use-backend-java.ps1` on Windows.
- **Mobile:** Flutter 3.44.8+ and Dart 3.12.2+ with Android SDK + `google_maps_flutter` (`--dart-define=GOOGLE_MAPS_API_KEY=...`).
- **Web Dashboard:** Node.js + Angular 21 CLI (`web-dashboard/`).
- **Database:** PostgreSQL 18 + PostGIS listening on `127.0.0.1:5432` (46 application tables managed forward-only by Flyway `V1`–`V9` with Hibernate `ddl-auto: validate`).
- **API & Broker:** Spring Boot 3.5.7 on port `8080` with 24 REST controllers (121 endpoint mappings) and STOMP WebSocket broker on `/ws`.

---

## 2. Quick Start Commands

### Option A: Unified Launcher (Recommended on Windows)
Double-click `START_SMART_AID.bat` or run:
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\run-all.ps1
```
This verifies PostgreSQL (`5432`), starts Spring Boot (`8080`, `SMARTAID_DEMO_SEED=true`), and starts the Angular ECC Web Dashboard (`4200`).

### Step 1: Database Verification
Smart Aid expects PostgreSQL running locally with database `smartaid` and role `smartaid_user`:
```powershell
Get-Service -Name "postgresql-x64-*"
powershell -ExecutionPolicy Bypass -File .\scripts\view-database.ps1
```
*(If bootstrapping from scratch on a clean machine, execute `database/bootstrap.sql` once via `psql -U postgres -f database/bootstrap.sql`.)*

### Step 2: Start the Backend Service
```powershell
. .\scripts\use-backend-java.ps1
$env:SMARTAID_DEMO_SEED = 'true'
$env:SMARTAID_TOMCAT_NIO2 = 'true'
cd d:\hamo\Projects\SmartAid\backend
.\mvnw.cmd spring-boot:run
```
- **Actuator Health Check:** [http://127.0.0.1:8080/actuator/health](http://127.0.0.1:8080/actuator/health)
- **Interactive Swagger / OpenAPI Docs:** [http://127.0.0.1:8080/swagger-ui/index.html](http://127.0.0.1:8080/swagger-ui/index.html)

### Step 3: Start the Angular ECC Web Dashboard
```powershell
cd d:\hamo\Projects\SmartAid\web-dashboard
npx ng serve --host 0.0.0.0 --port 4200
```
Open [http://127.0.0.1:4200/](http://127.0.0.1:4200/). When opened over LAN, `resolveApiBase()` defaults to `http://<hostname>:8080`.

### Step 4: Run or Build the Flutter Mobile Application
```powershell
cd d:\hamo\Projects\SmartAid\mobile
flutter pub get
# Physical phone on same Wi-Fi LAN (replace with your PC Wi-Fi IP):
flutter run --dart-define=API_BASE_URL=http://YOUR_PC_LAN_IP:8080 --dart-define=GOOGLE_MAPS_API_KEY=SMARTAID_PLACEHOLDER_UNSET_GOOGLE_MAPS_KEY
```
Or build APKs (preserving `SmartAid-V1.apk` untouched):
```powershell
.\scripts\build-android-debug.ps1
.\scripts\build-android-release.ps1 -GoogleMapsApiKey SMARTAID_PLACEHOLDER_UNSET_GOOGLE_MAPS_KEY
```
On any installed APK, the server icon on Login and **Settings → Server Configuration** allows switching `API_BASE_URL` at runtime without rebuilding.

---

## 3. Automated Test & E2E Commands

### Backend Automated Test Suite (JUnit 5 + Spring Boot)
```powershell
. .\scripts\use-backend-java.ps1
cd d:\hamo\Projects\SmartAid\backend
.\mvnw.cmd test -B
```
*Executes all 61 backend unit & WebMvc security/validation tests.*

### Web Dashboard Typecheck, Unit Tests & Build (Angular 21 + Vitest)
```powershell
cd d:\hamo\Projects\SmartAid\web-dashboard
npx tsc --noEmit
npx ng test --watch=false
npx ng build
```
*Executes TypeScript check, 22 Vitest specs across 5 files, and production build.*

### Flutter Mobile Test Suite (Format, Analyze & Tests)
```powershell
cd d:\hamo\Projects\SmartAid\mobile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```
*Executes static analysis (0 issues) and 97 widget/unit tests.*

### Live Full-Stack E2E Suites (Backend Must Be Running)
```powershell
# 28-step multi-device / all-9-role simulation:
powershell -ExecutionPolicy Bypass -File .\scripts\test-multi-device-simulation.ps1

# Master 164-test 4-tier opaque-box E2E harness:
powershell -ExecutionPolicy Bypass -File .\scripts\test-e2e-all-tiers.ps1 -Tier All -BaseUrl http://127.0.0.1:8080
```

---

## 4. Demo Accounts (9 Roles)

When running with local demo seed enabled (`SMARTAID_DEMO_SEED=true`), all 9 local demo accounts use password `SmartAidDemo2026!`:

| Role | Email | Primary Workspace |
| :--- | :--- | :--- |
| **USER (Citizen)** | `demo.user@smartaid.local` | Pulsing SOS, Live Active Tracking, Map, Medical Profile |
| **VOLUNTEER** | `demo.volunteer@smartaid.local` | Nearby Emergencies, Mission Lifecycle, Live GPS, Training |
| **EMS** | `demo.ems@smartaid.local` | Operations Center, Multi-Responder Dispatch, Smart ER, Disaster |
| **HOSPITAL** | `demo.hospital@smartaid.local` | Hospital Portal, Live Congestion, Transit Handovers |
| **PHARMACIST** | `demo.pharmacist@smartaid.local` | Pharmacy Order Queue & Courier Delivery Tracking |
| **LAB_STAFF** | `demo.lab@smartaid.local` | Diagnostic Lab Appointments & Result Publication |
| **BLOOD_BANK_STAFF** | `demo.bloodbank@smartaid.local` | Blood Inventory & Emergency Blood Requests |
| **DOCTOR** | `demo.doctor@smartaid.local` | Telemedicine Consultations & Patient Handovers |
| **ADMIN** | `demo.admin@smartaid.local` | Web ECC, 9-Role RBAC Roster, Volunteer/Hospital Verification, Audit |

> [!TIP]
> **One-Tap Persona Switching:**  
> Tap the quick-switch control in mobile or use the 9 role quick-fill chips on the Web ECC login screen to test each persona locally.
