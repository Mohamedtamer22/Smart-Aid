# Smart Aid — Integration and QA Report

**Executed locally on 2026-12-04.** All commands below completed successfully unless a limitation is explicitly stated.

## Backend, database, and real-time integration

```powershell
cd backend
. ..\scripts\use-backend-java.ps1
.\mvnw.cmd test -q
```

Result: **102 tests, 0 failures, 0 errors, 0 skipped** across 30 Surefire reports. The suite included `HealthcareWorkflowsPostgresIntegrationTest` (3 tests) and `PostgresOutboxAndStompIntegrationTest` (2 tests). Test logs confirmed `jdbc:postgresql://127.0.0.1:5432/smartaid_test`; Flyway validated migrations V1–V10 and found the schema current. This did not alter the live `smartaid` database.

The STOMP/outbox coverage exercises persisted notification events and deliveries, authorized user and ECC routing, rejected unauthorized subscriptions, and hospital-handover recipient isolation.

## Angular dashboard

```powershell
cd web-dashboard
npx ng test --watch=false
npx ng build
```

Result: **6 test files, 25 tests passed**; the production build completed at `web-dashboard/dist/web-dashboard`.

The build issued two non-fatal warnings: the initial bundle is 238.76 kB above the configured 500 kB budget, and `leaflet` is a CommonJS optimization bailout. Neither caused a build failure.

## Flutter and Android

```powershell
cd mobile
flutter pub get
flutter analyze
$env:FLUTTER_TEST='true'; flutter test
flutter build apk --release --no-pub --dart-define=API_BASE_URL=http://10.0.2.2:8080 --dart-define=GOOGLE_MAPS_API_KEY=SMARTAID_PLACEHOLDER_UNSET_GOOGLE_MAPS_KEY
```

Result: dependency resolution completed; `flutter analyze` reported **No issues found**; **97/97 Flutter tests passed**; the release-mode APK built successfully. The `FLUTTER_TEST` environment guard keeps real geolocation timers/streams out of widget tests.

## Device availability

`adb devices` returned no attached device and the emulator AVD list was empty. The APK was therefore not installed or manually smoke-tested on Android hardware. No such test is claimed.

## External-service limits

- FCM credentials were absent, so Spring selected the clearly labeled `SandboxFcmPushAdapter`; no live device push was asserted.
- The build uses a non-secret Maps placeholder, so live map tiles/SDK use with a provisioned API key was not exercised.
- The Android artifact is debug-signed despite release-mode compilation; it is not distribution-ready. See the release report for the certificate and signature details.
