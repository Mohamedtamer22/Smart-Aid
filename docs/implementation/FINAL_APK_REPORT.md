# Smart Aid — Final APK Report

**Built from:** `D:\hamo\Projects\SmartAid\mobile`
**Final artifact:** `D:\hamo\Projects\SmartAid\SmartAid-V2.apk`

## Fresh build evidence

```powershell
flutter clean
flutter pub get
flutter build apk --release --dart-define=API_BASE_URL=http://10.0.2.2:8080 --dart-define=GOOGLE_MAPS_API_KEY=SMARTAID_PLACEHOLDER_UNSET_GOOGLE_MAPS_KEY
```

The first fresh build exposed duplicate entries in Gradle's generated `compressReleaseAssets` cache. No source file was changed. After confirming that `mobile/build` and `mobile/.dart_tool` had no user changes or tracked files, `flutter clean` removed only generated build artifacts and the rebuilt release APK succeeded.

| Property | Verified value |
|---|---|
| File exists | Yes |
| Size | 62,163,563 bytes (59.3 MiB) |
| SHA-256 | `D053E7DB2171F79BB6229FADA4AE253D62898404CA236DA8A388E7F40EC9C4E6` |
| ZIP integrity | Valid ZIP; 144 entries; `AndroidManifest.xml` and `classes.dex` present |
| Application ID | `com.smartaid.mobile` |
| Version name / code | `1.0.2` / `3` |
| SDK | min 24; target/compile 36 |
| Build mode | Flutter `--release` |
| Signature | APK Signature Scheme v2 verified |
| Certificate | `C=US, O=Android, CN=Android Debug` |
| Certificate SHA-256 | `BD3F1EFD4D3F059C696A59ECF8FA20E3DD55726603E61816FE12CC026381CE71` |

## Replacement safety

Before writing the fresh build to `SmartAid-V2.apk`, the previous root artifact was copied byte-for-byte to:

`docs/implementation/verified-delivery-2026-12-04/artifacts/SmartAid-V2-before-final-integrated-build.apk`

That preserved artifact has SHA-256 `921F01846900CB8B3102569EAA80393550CE7D822B1C19A49744CA269590F30B`.

## Distribution status

This is a valid local demonstration APK, not a production-distribution artifact: the release configuration intentionally uses Android debug signing. No Android device or emulator was attached, so installation/launch testing is pending. A private release keystore must be supplied outside the repository before external distribution.
