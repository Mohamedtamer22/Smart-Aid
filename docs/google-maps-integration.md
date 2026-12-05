# Historical Google Maps Integration Notes — Superseded

> [!WARNING]
> **This is not the current map setup guide.** The current mobile repository no longer depends on `google_maps_flutter`. It uses `flutter_map`, `latlong2`, and OpenStreetMap raster tiles. Do not follow the API-key, billing, Gradle placeholder, or Google Maps troubleshooting instructions in the historical material below.

For the current implementation, see [OpenStreetMap Integration and Tile Policy](openstreetmap-integration.md).

The material below is retained as a historical record of the previous Google Maps integration. It is not evidence that Google Maps is currently enabled, configured, or required by the mobile application.

---

## Historical reference — previous implementation only

# Google Maps SDK Integration Guide — Smart Aid Mobile

> **Safety & Compliance Notice (Prototype Only):** Smart Aid integrates the official `google_maps_flutter` SDK exclusively for interactive **map display and authorized geospatial visualization**. It does **NOT** enable or bill Google Routes API, Directions API, Places API, traffic-aware routing, turn-by-turn navigation, or paid ETA calculations. Smart Aid is a safety-aware coordination prototype, not a certified medical device, HIPAA-regulated clinical store, or official emergency dispatch authority (`123` / `911`).

---

## 1. Architecture & Migration Summary

Smart Aid transitioned mobile map rendering from `flutter_map` (OpenStreetMap tile dependency) to the official **`google_maps_flutter: ^2.10.0`** plugin while keeping all operational data strictly mediated by the Spring Boot backend and PostgreSQL/PostGIS:

```text
Flutter App (LiveMapPage + SmartAidMapView)
   │  Geolocator (client GPS with explicit permission/status states)
   │  REST API: GET /api/map/feed?includeIncidents=...&priority=...&radiusKm=...
   ▼
Spring Boot Backend (MapController -> MapService, RBAC-scoped per role)
   ▼
PostgreSQL 18 + PostGIS (GEOGRAPHY(POINT, 4326), GIST indexes)
```

### Key Mobile Files
- `mobile/pubspec.yaml`: `google_maps_flutter: ^2.10.0`, `geolocator: ^14.1.0`.
- `mobile/lib/shared/widgets/smart_aid_map_view.dart`: Reusable map widget rendering native `GoogleMap` on Android/mobile, with deterministic marker diffing, `My Location` layer toggle, filter controls, and a pure-Flutter headless widget-test fallback when `FLUTTER_TEST` is set.
- `mobile/lib/features/map/live_map_page.dart`: Full-screen multi-layer emergency operations map supporting citizen, volunteer, EMS, hospital, healthcare, and admin RBAC scopes.
- `mobile/lib/features/map/map_controller.dart` & `map_repository.dart`: Riverpod state, 250 ms filter debounce, and Dio REST fetch to `GET /api/map/feed`.
- `mobile/lib/features/map/map_filter_sheet.dart` & `map_info_sheets.dart`: Interactive filter modal (priority, status, emergency type, radius km, layer toggles) and detailed bottom sheets (Incident + Smart ER link for EMS/Admin, Responder, Hospital with `DEMO • LOCAL_SANDBOX` badges, AED, Ambulance).
- `mobile/lib/core/location/location_service.dart`: High-precision `LocationResult` state machine (`acquired`, `lastKnown`, `serviceDisabled`, `permissionDenied`, `permissionDeniedForever`, `timeout`, `unavailable`) without silent fake coordinate substitution.
- `mobile/lib/features/emergency/active_emergency_page.dart`: Embeds `SmartAidMapView` with live responder/incident markers cleanly wrapped for gesture handling.

---

## 2. API Key Configuration (Environment-Based, Zero Secrets in Git)

Never hardcode API keys in Dart, Kotlin, Swift, `AndroidManifest.xml`, `Info.plist`, or `.env` committed to Git.

### Android Configuration (`mobile/android/app/build.gradle.kts` & `AndroidManifest.xml`)
1. `mobile/android/app/build.gradle.kts` decodes Flutter's Base64 `--dart-define` entries (`GOOGLE_MAPS_API_KEY`), falls back to Gradle project property / `GOOGLE_MAPS_API_KEY` env var / safe buildable placeholder (`SMARTAID_PLACEHOLDER_UNSET_GOOGLE_MAPS_KEY`), and sets `manifestPlaceholders["GOOGLE_MAPS_API_KEY"]`.
2. `mobile/android/app/src/main/AndroidManifest.xml` injects:
   ```xml
   <meta-data
       android:name="com.google.android.geo.API_KEY"
       android:value="${GOOGLE_MAPS_API_KEY}" />
   ```
3. Build or run with your local key at compile time:
   ```powershell
   cd mobile
   flutter build apk --debug --dart-define=API_BASE_URL=http://10.0.2.2:8080 --dart-define=GOOGLE_MAPS_API_KEY=YOUR_RESTRICTED_ANDROID_KEY
   # Or use the release helper script:
   ..\scripts\build-android-release.ps1 -GoogleMapsApiKey YOUR_RESTRICTED_ANDROID_KEY
   ```

### iOS Configuration (`mobile/ios/Runner/Info.plist` & `AppDelegate.swift`)
*(Note: Verified statically by file inspection; iOS Xcode/CocoaPods compilation is unavailable on this Windows host.)*
1. `mobile/ios/Runner/Info.plist` declares `NSLocationWhenInUseUsageDescription`, `NSLocationAlwaysAndWhenInUseUsageDescription`, and `<key>GOOGLE_MAPS_API_KEY</key><string>$(GOOGLE_MAPS_API_KEY)</string>`.
2. `mobile/ios/Runner/AppDelegate.swift` guards `import GoogleMaps` with `#if canImport(GoogleMaps)` and only calls `GMSServices.provideAPIKey(...)` if the resolved bundle value is non-empty and not a placeholder.
3. On macOS before archiving for iOS, run `pod install` inside `mobile/ios/` and define `GOOGLE_MAPS_API_KEY` inside an untracked `Secrets.xcconfig` included by `Debug.xcconfig` / `Release.xcconfig`.

---

## 3. Production API Key Restrictions & Scope Boundaries

When provisioning a real Google Cloud API key at [Google Cloud Console Credentials](https://console.cloud.google.com/google/maps-apis/credentials?utm_campaign=gmp_git_agentskills_v1) (or prototyping via [Maps Demo Key](https://mapsplatform.google.com/maps-demo-key?utm_campaign=gmp_git_agentskills_v1)):

1. **Application Restrictions (Android):** Restrict key to **Android apps** using package name `com.smartaid.mobile` and your debug/release signing **SHA-1 certificate fingerprint**.
2. **Application Restrictions (iOS):** Restrict key by your iOS Bundle ID (`com.smartaid.mobile`).
3. **API Restrictions:** Enable **only**:
   - **Maps SDK for Android**
   - **Maps SDK for iOS** *(if building on macOS)*
4. **Disabled / Out-of-Scope Billed APIs:** Do **not** enable or call Routes API, Directions API, Places API, Distance Matrix API, or Road Speed/Traffic APIs unless an authorized billing & compliance review explicitly approves them.
5. **Terms of Service & AUP Reminders:**
   - geospatial coordinates cached from Google Maps services are governed by Service Specific Terms (typically max **30 consecutive calendar days**); Smart Aid stores citizen/volunteer/hospital coordinates from user devices and `V1–V9` PostgreSQL records, not Google Places/Maps scraped content.
   - Google Maps Platform Acceptable Use Policy (AUP) restricts High-Risk Activities (live emergency dispatch services / HIPAA-regulated production records); Smart Aid remains strictly a demonstration prototype.

---

## 4. Location Permissions & Privacy Rules

- `ACCESS_FINE_LOCATION` and `ACCESS_COARSE_LOCATION` are requested explicitly via `Geolocator` (`LocationService.resolveCurrentLocation`), never assumed granted.
- Denied, permanently denied, and GPS-disabled states render explicit recovery messaging and manual location fallback options rather than crashing or faking coordinates.
- No continuous background GPS polling runs when `LiveMapPage` or map widgets are unmounted; `LiveMapController` cleans up debounce timers (`onDispose`) and `SmartAidMapView` disposes `GoogleMapController`.
- **RBAC Privacy Filtering (`GET /api/map/feed`):**
  - `USER`: sees only their own incidents and responders actively assigned to their incident (never standby volunteer home locations or ambulance roster).
  - `HOSPITAL`: sees hospital-selected/handed-over incidents without citizen PII (`notesSummary` masked, medical profile excluded).
  - `VOLUNTEER`: sees own marker + eligible nearby searching incidents matching verified skills/radius.
  - `EMS` / `ADMIN`: full operational visibility across incidents, verified available/assigned responders, hospitals, AEDs, and ambulances.

---

## 5. Testing & Troubleshooting

### Automated Tests
```powershell
cd mobile
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```
Covered map/location test suites:
- `test/smart_aid_map_view_test.dart`: fallback rendering, incident markers by priority, filter sheet overflow guard.
- `test/live_map_page_test.dart`: RBAC marker visibility across roles, bottom info sheets, filter propagation, `NearbyResourcesPage` map navigation.
- `test/location_service_test.dart`: `LocationStatus` states (`acquired`, `lastKnown`, `permissionDenied`, `permissionDeniedForever`, `serviceDisabled`, `timeout`) via mocked `LocationPlatformAdapter`.

### Troubleshooting
- **Gray/blank map tiles on Android device/emulator:** Happens intentionally when built with `SMARTAID_PLACEHOLDER_UNSET_GOOGLE_MAPS_KEY` (validates SDK wiring without billing). Supply a valid restricted Maps SDK for Android key via `--dart-define=GOOGLE_MAPS_API_KEY=...` and ensure Play Services + internet access exist on the device.
- **No physical device or emulator detected on Windows:** Verify with `& 'C:\Users\NTG SCHOOL\AppData\Local\Android\sdk\platform-tools\adb.exe' devices` and `emulator.exe -list-avds`. At verification time, **0 devices and 0 AVDs** were present on this host, so live tile rendering on Android hardware remains an explicit post-key hardware check.
