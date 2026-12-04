# Smart Aid — Release Artifact Report

**Prepared:** 2026-12-04
**Release status:** local demonstration artifact verified; **not approved for external production distribution**.

## Android artifact

| Property | Value |
|---|---|
| Artifact | `mobile/build/app/outputs/flutter-apk/app-release.apk` |
| Size | 62,163,555 bytes |
| SHA-256 | `551868C4B35B15B095CC46CCF54BA1712FEEB9F9AB5939FF84BDE9177283649B` |
| Package | `com.smartaid.mobile` |
| Version | `1.0.2` (version code 3) |
| SDK range | min 24; target/compile 36 |
| Build invocation | `flutter build apk --release --dart-define=API_BASE_URL=http://10.0.2.2:8080 --dart-define=GOOGLE_MAPS_API_KEY=...` |
| Signature | APK Signature Scheme v2 verified; signer is the Android debug certificate |

`SmartAid-V1.apk` was preserved untouched. The verified artifact remains in the Flutter build-output path above; no potentially pre-existing root-level V2 artifact was overwritten.

## Distribution gate

The current `release` Gradle configuration intentionally uses debug signing for local demonstration use. As stated in [mobile/android/RELEASE_SIGNING.md](mobile/android/RELEASE_SIGNING.md), external distribution requires all of the following:

1. Create and securely store a private release keystore outside the repository.
2. Inject release signing configuration through the secure build environment; never commit key material, passwords, aliases, or `key.properties`.
3. Rebuild and verify the APK/AAB signature with the release certificate.
4. Install and smoke-test on a physical Android device.
5. Supply a real Maps key only through `--dart-define=GOOGLE_MAPS_API_KEY=...` if map functionality is needed, and use a trusted LAN/API configuration appropriate to the test environment.

## Verified release-adjacent checks

- Flutter analyzer: zero errors (two informational style lints).
- Flutter test suite: 97/97 passed.
- Backend suite: 102/102 passed, including guarded PostgreSQL workflows and authenticated REST/STOMP/outbox integration coverage.
- Angular suite: 22/22 passed; production build completed.
- Isolated backend health check: HTTP 200 with `{"status":"UP"}`.

## Known release blockers

- No USB device or Android Virtual Device was present, so installation/launch evidence is unavailable.
- The artifact is debug-signed, not production-signed.
- Live FCM and real Google Maps service validation were intentionally not performed.

The artifact is suitable only for controlled local demonstration after the operator supplies the appropriate local backend endpoint. Smart Aid remains a research prototype and must not be represented as a certified medical device, diagnostic service, or replacement for official emergency response numbers.
