# Role and permission matrix

Derived from `@PreAuthorize` annotations and class-level rules at `main` `17eb39a` (READ-ONLY). Seeded roles (verified in the live V1-V8 database): USER, VOLUNTEER, EMS, ADMIN, HOSPITAL, PHARMACIST, LAB_STAFF, BLOOD_BANK_STAFF, DOCTOR.

Anything not listed here and not under `/api/auth/**` requires an authenticated user with no role restriction. Full per-endpoint inventory: `../API_ENDPOINTS_GENERATED.md`.

| Area | Endpoint group | Access |
|---|---|---|
| Admin | `/api/admin/**` | ADMIN |
| Analytics | `GET /api/analytics/dashboard` | EMS, ADMIN, VOLUNTEER |
| Analytics | `GET /api/analytics/research/smart-er-comparison` | EMS, ADMIN |
| Disaster | `GET /api/disaster/status` | any authenticated user |
| Disaster | `GET /api/disaster/overview`, `PATCH /api/disaster/incidents/{id}/triage` | EMS, ADMIN, VOLUNTEER |
| Disaster | `POST /api/disaster/activate`, `/deactivate` | EMS, ADMIN |
| EMS | `/api/ems/**` | EMS, ADMIN |
| Hospital partner | `/api/hospital-partner/**` | HOSPITAL |
| Smart ER | `/api/smart-er/**`, hospital congestion endpoints | EMS, ADMIN (hospital update: HOSPITAL, EMS, ADMIN) |
| Volunteers | `/api/volunteers/**` (profile, skills, certifications, missions) | VOLUNTEER (own data) |
| Smart dispatch | `/api/dispatch/**` | EMS, ADMIN |
| Resources | AED write endpoints | ADMIN, EMS |
| Resources | Ambulance reads | any authenticated user; writes EMS, ADMIN |
| Healthcare - pharmacy | pharmacy + medicine order writes | PHARMACIST, ADMIN; most reads any authenticated user |
| Healthcare - laboratory | lab writes | LAB_STAFF, ADMIN; some reads LAB_STAFF, DOCTOR, ADMIN; most reads any authenticated user |
| Healthcare - blood bank | inventory/request writes | BLOOD_BANK_STAFF, ADMIN; transfers also HOSPITAL; reads any authenticated user |
| Healthcare - providers | doctor/provider writes | DOCTOR, ADMIN; reads any authenticated user |
| Healthcare - deliveries | medical delivery management | PHARMACIST, ADMIN |
| Healthcare - handovers | create | EMS, ADMIN; read/update HOSPITAL, EMS, DOCTOR, ADMIN |
| Incidents, notifications, profile, training, triage, users/me | various | no `@PreAuthorize`: any authenticated user (ownership checked inside services where applicable) |
| Auth | `/api/auth/**` | public |

## Service-level rules (not annotations)
- Incident transitions: coordinators (EMS/ADMIN) may perform any allowed transition; the reporter may only cancel, and only from NEW or SEARCHING. `assignResponder` requires SEARCHING.
- WebSocket `SUBSCRIBE /topic/incidents/{id}`: reporter, EMS/ADMIN, or a volunteer with a response row for that incident.
- Admin verifies volunteers (`POST /api/admin/volunteers/{id}/verify`).

## Known gaps
- 13 healthcare read endpoints are open to any authenticated user including citizens (A11) - intended as a directory? Needs a product decision.
- `@PreAuthorize` is absent on some mutating endpoints whose only guard is in-service ownership checks; keep that pattern explicit when adding endpoints.
