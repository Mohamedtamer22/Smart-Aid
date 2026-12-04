# Smart Aid — Security and Configuration Report

## Credentials and configuration

- `.env.example` contains placeholders only; real `.env` files, database passwords, JWT secrets, Maps keys, FCM credentials, and release keystores are not committed.
- Google Maps is supplied only using `--dart-define=GOOGLE_MAPS_API_KEY=...` and Gradle manifest placeholders. The verified APK uses `SMARTAID_PLACEHOLDER_UNSET_GOOGLE_MAPS_KEY`.
- `FCM_CREDENTIALS_PATH` was not configured. The backend explicitly selected sandbox behavior rather than implying live push success.
- The automated backend run was constrained to `smartaid_test`; no live `smartaid` database mutation, reset, truncation, or drop occurred.

## Authorization and data handling

- REST APIs use JWT authentication and server-side role/ownership checks.
- WebSocket connection and subscription authorization are enforced server-side, including user, ECC, incident, and organization scopes.
- Angular preserves a visible offline/synchronization state for connection failures instead of silently showing empty data.
- Notification push payloads are intentionally zero-PHI; sensitive detail is retrieved only after authenticated navigation.

## Release security status

The current APK is compiled in release mode but signed with the Android debug certificate. APK Signature Scheme v2 verified. It must be rebuilt with a private, securely provisioned release keystore before external distribution. No key material was created or stored in this repository.

## Review evidence

Backend 102/102, Angular 25/25 plus production build, Flutter static analysis with no issues, and Flutter 97/97 tests passed. The precise artifact checksum, signature details, and device-test limitation are in [the release report](SMARTAID_RELEASE_REPORT.md).
