---
name: smartaid-local-verification
description: >-
  Run non-destructive database inspection, Spring Boot backend tests, Angular ECC tests/build,
  Flutter analyze/test/APK builds, and Android device checks for the Smart Aid Windows workspace.
---

# Smart Aid Local Verification Workflow

## 1. Verify Live PostgreSQL Data & Running Ports
- Inspect database counts without modifying data (run outside sandbox for local socket access):
  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File scripts/view-database.ps1
  ```
- Check active ports (`5432` PostgreSQL, `8080` Spring Boot, `4200` Angular):
  ```powershell
  Get-NetTCPConnection -LocalPort 5432,8080,4200 -ErrorAction SilentlyContinue | Select-Object LocalAddress,LocalPort,State,OwningProcess
  ```

## 2. Backend Verification (Spring Boot)
```powershell
cd backend
. ..\scripts\use-backend-java.ps1
.\mvnw.cmd test
```
Verify the Maven run reports zero failures and zero errors.

## 3. Web Dashboard Verification (Angular)
```powershell
cd web-dashboard
npx ng test --watch=false
npx ng build
```
Verify Vitest passes all spec files and `dist/web-dashboard` builds without errors.

## 4. Mobile Verification & APK Build (Flutter + Google Maps Placeholder)
```powershell
cd mobile
flutter pub get
dart analyze
flutter test
flutter build apk --debug --dart-define=GOOGLE_MAPS_API_KEY=AIzaSy_SMARTAID_PLACEHOLDER_KEY
```
Verify `dart analyze` reports zero errors and `build\app\outputs\flutter-apk\app-debug.apk` is produced cleanly.

## 5. Android Device / Emulator Availability Check
Use literal Android SDK paths when `adb` is not on global `PATH`:
```powershell
& 'C:\Users\NTG SCHOOL\AppData\Local\Android\sdk\platform-tools\adb.exe' devices
& 'C:\Users\NTG SCHOOL\AppData\Local\Android\sdk\emulator\emulator.exe' -list-avds
```
Never report hardware or emulator UI rendering as tested when no device or AVD is attached.
