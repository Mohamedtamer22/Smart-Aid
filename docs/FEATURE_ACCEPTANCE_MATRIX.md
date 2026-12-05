# Smart Aid Feature Acceptance Matrix

**Last Updated:** 2026-11-29  
**Verification Method:** Live PostgreSQL 18 + PostGIS (`V1`–`V9`), Spring Boot 3.5.7 test suite (`61/61`), Flutter test suite (`97/97` + release `SmartAid-V2.apk` & debug APK), Angular 21 Vitest (`22/22`) + production build + Lighthouse Accessibility (`100/100`), live multi-device simulation (`28/28`), and 4-tier E2E suite (`scripts/test-e2e-all-tiers.ps1`).  
**Scope Notice:** Safety-aware research prototype only; never a certified medical device or replacement for official emergency numbers (`123` / `911`).

---

## 1. Feature-by-Feature Acceptance Matrix

| Feature Group | Key Implementation Files | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **Authentication, JWT & 9-Role RBAC** | `AuthService.java`, `JwtService.java`, `SecurityConfig.java`, `AuthRateLimitFilter.java`, `auth.service.ts`, `auth_repository.dart` | **VERIFIED** | BCrypt hashing, HMAC-SHA256 JWT + SHA-256 hashed rotating refresh tokens, 9 roles (`USER`, `VOLUNTEER`, `EMS`, `HOSPITAL`, `ADMIN`, `PHARMACIST`, `LAB_STAFF`, `BLOOD_BANK_STAFF`, `DOCTOR`), self-reg privilege escalation blocked (`403`/`401` across E2E Tiers 1–4 & `SecurityRbacWebMvcTest`). |
| **Citizen SOS, Idempotency & Offline Non-Alerted Drafts** | `IncidentController.java`, `IncidentService.java`, `SosController`, `OfflineEmergencyPage`, `ActiveEmergencyPage` | **VERIFIED** | Server-side idempotency (`Idempotency-Key` + `pg_advisory_xact_lock`), rule-based triage (`CARDIAC`/`MEDICAL`/etc.), no fabricated offline IDs, explicit `"not alerted until synced"` offline draft flow (`f11_contracts_and_safety_test.dart`, `healthcare_and_offline_test.dart`). |
| **Multi-Responder Dispatch (Up to 3 Responders)** | `EmsService.java`, `VolunteerService.java`, `SmartDispatchService.java`, `responder-dispatch-panel.component.ts` | **VERIFIED** | Deadlock-free `FOR UPDATE` UUID-ordered locking; assigns up to 3 distinct verified responders (`PRIMARY_RESPONSE`, `TRIAGE_CPR_SUPPORT`, `AED_CROWD_CONTROL`); broadcasts `/topic/incidents/{id}` (`EmsMultiResponderServiceTest`, `VolunteerMultiResponderTest`, `T1-F03-*`, `T2-F03-*`). |
| **Volunteer Telemetry, Certification & Verification** | `VolunteerProfile`, `VolunteerService.java`, `TrainingService.java`, `LocationService`, `VolunteerTelemetryController` | **VERIFIED** | GPS permission/disabled handling without silent overrides (`location_service_test.dart`), throttled live coordinates, CPR/AED quiz certification synced across `volunteer_certifications` (`Timestamp.from`), admin verification (`T1-F09-*`, `T3-PAIR-10`). |
| **Google Maps SDK & Unified `/api/map/feed`** | `SmartAidMapView`, `LiveMapPage`, `SpatialMapComponent`, `MapService.java`, `MapController.java`, `build.gradle.kts` | **VERIFIED** | Official `google_maps_flutter` (`flutter_map`/`latlong2` removed), `--dart-define=GOOGLE_MAPS_API_KEY` + Android `manifestPlaceholders` + iOS `Info.plist` placeholder, role-scoped 5-layer feed (`T1-F05-*`, `T1-F08-*`, `T1-F10-*`, `T2-F05-*`, `T2-F08-*`). |
| **Smart ER, Hospital Capacity & Disaster Mode (`V9`)** | `SmartErService.java`, `HospitalService.java`, `DisasterService.java`, `DisasterModeState.java`, `AnalyticsService.java` | **VERIFIED** | Live congestion updates propagate across `/api/hospitals`, `/api/smart-er`, and `/api/map/feed`; persistent V9 `disaster_mode_state` & START triage tagging; 3-strategy `LOCAL_SANDBOX` research benchmarks (`T1-F04-*`, `T1-F06-*`, `T3-PAIR-08`). |
| **Connected Healthcare (8 Portals)** | `Pharmacy*`, `BloodBank*`, `Laboratory*`, `MedicalProvider*`, `Handover*`, `OrganizationPortalPage` | **VERIFIED** | Pharmacy OTC & medical delivery tracking, Blood Bank inventory & requests, Lab appointments & `PUT /result`, Doctor telemedicine & ED handovers (`HealthcareServiceTest`, `T1-F07-04..05`, `T3-PAIR-11..14`, `T4-SCEN-04`, `test-multi-device-simulation.ps1`). |
| **Web ECC Command Center & Live Bidirectional Sync** | `web-dashboard/src/app/app.ts`, `SpatialMapComponent`, `IncidentSocket`, `ActiveEmergencyPage`, `VolunteerDashboardPage`, `EmsDashboardPage` | **VERIFIED** | Web ECC auto-polls every 5s + displays explicit offline banner on HTTP `0/502/504`; Mobile subscribes to STOMP `/topic/incidents/{id}` (`IncidentSocket`) + background poll timers; EN `LTR` & AR `RTL` verified (`app.spec.ts`, Lighthouse A11y `100/100`, live Chrome sync confirmed). |

---

## 2. API Contract & Route Compatibility Summary

All documented and requested routes have been implemented and validated:

- `POST /api/auth/register` (Citizen, Volunteer, Hospital)
- `POST /api/auth/login` (JWT + Refresh Token)
- `POST /api/auth/refresh` (Rotated Refresh Token)
- `POST /api/auth/logout` (Revocation)
- `GET /api/users/me` (Current User & Roles)
- `POST /api/incidents` (Idempotent SOS creation)
- `GET /api/incidents/mine` & `GET /api/incidents/my` (User incidents)
- `GET /api/incidents/{id}` (Incident detail)
- `PATCH /api/incidents/{id}/status` & `POST /api/incidents/{id}/status` (Status transition)
- `POST /api/incidents/{id}/accept` & `POST /api/volunteers/incidents/{id}/accept` (Volunteer accept)
- `GET /api/smart-er/{incidentId}` & `GET /api/smart-er/incidents/{incidentId}/recommendations` (Smart ER ranking)
- `GET /api/hospitals` (Verified hospitals directory)
- `GET /api/aed-devices` (Verified AED directory)
- `GET /api/ambulances` (Fleet management)
- `GET /api/map/feed` (Role-scoped 5-layer spatial feed)
- `POST /api/ems/incidents/{incidentId}/assign-responders` (Multi-responder dispatch up to 3 responders)
- `GET /api/analytics/dashboard`, `/api/analytics/research/smart-er-comparison`, `/api/analytics/sandbox-status`
- `WS /ws` (STOMP broker over WebSocket with JWT handshake & `/topic/incidents/{id}` authorization)

---

## ISEF Submission Package Reference — 2026-11-16

A comprehensive ISEF submission package (26 files) is available in `Smart_Aid_ISEF_Submission/`.  
Feature verification matrix: `Smart_Aid_ISEF_Submission/Feature_Verification_Matrix.xlsx` (18 features × 9 technical layers).  
API endpoint inventory: `Smart_Aid_ISEF_Submission/API_Endpoint_Inventory.xlsx` (58 unique endpoints).  
Test case matrix: `Smart_Aid_ISEF_Submission/Test_Case_Matrix.xlsx` (40 executed test cases + proposed).  
Master audit: `Smart_Aid_ISEF_Submission/Project_Audit_Final_Report.md`.
