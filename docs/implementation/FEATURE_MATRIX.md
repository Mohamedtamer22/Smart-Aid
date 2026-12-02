# Feature matrix (Phase 0)

Repo snapshot: `main` at `17eb39a`, December 2, 2026. Status is derived from reading the source (READ-ONLY) except where marked VERIFIED-RUN (see BASELINE_AUDIT.md for what was executed).

Legend: **Built** = code exists and is wired end to end. **Partial** = some layers exist, key behavior missing or unverified. **Not built** = no implementation found.

Note: "PR #26" below is the `fixes/smartaid-review` pull request, closed without merging on Dec 2, 2026. Its branch still exists, but nothing it changed is on `main`.

## Emergency core

| Feature | Status | Notes |
|---|---|---|
| Citizen incident reporting (`POST /api/incidents`) | Built | Optional `Idempotency-Key` header (A12) |
| Incident state machine (NEW -> ... -> RESOLVED/CANCELLED) | Built | See `contracts/WORKFLOW_STATE_MACHINES.md` |
| Volunteer dispatch and mission workflow | Built | V3 schema; accept/arrive/complete/cancel |
| Multi-responder emergency responses | Built | V8 `emergency_responses` |
| EMS dashboard and assignment | Built | `ems` module, EMS/ADMIN only |
| Hospital recommendation (Smart ER) | Built | `smarter` module; scoring is hardcoded (A14) |
| Ambulance tracking | Partial | Tables and endpoints exist; positions are manual updates, no live GPS feed verified |
| Triage assessments | Built | `triage` module |
| Real-time incident updates (WebSocket) | Built | Per-incident topic with authorization; publish-after-commit fix is in PR #26 (A3) |
| Disaster mode | Partial | Works, but state is in-memory (A2) and its broadcast path is broken on `main` (A1, fixed in PR #26) |

## Notifications

| Feature | Status | Notes |
|---|---|---|
| Persistent notification records + read API | Built | `notifications` table, `GET /api/notifications`, mark-read |
| Notification fan-out on incident events | Partial | Only `EMERGENCY_ALERT` to the reporter on `main` (A4); PR #26 adds `STATUS_CHANGED` |
| Delivery tracking, retry, idempotency | Not built | Target design: `contracts/NOTIFICATION_ROUTING.md` |
| Transactional outbox | Not built | Planned (V10 migration + backend, separate PR) |
| FCM / push delivery | Not built | No credentials, no adapter; do not claim delivery without device verification |
| Unread count endpoint | Not built | Service method exists in PR #26; no endpoint yet |

## Healthcare network (V8)

| Feature | Status | Notes |
|---|---|---|
| Hospitals, specialties, resources | Built | Read endpoints open to any authenticated user (A11) |
| Pharmacies, inventory, medicine orders | Built | PHARMACIST/ADMIN writes |
| Laboratories, services, appointments | Built | LAB_STAFF/ADMIN writes |
| Blood banks, inventory, requests | Built | BLOOD_BANK_STAFF/ADMIN writes |
| Doctors / medical providers, appointments | Built | DOCTOR/ADMIN writes |
| Medical deliveries and handovers | Built | PHARMACIST / EMS / HOSPITAL / DOCTOR per endpoint |
| Hospital partner onboarding | Built | `hospital_partner_requests`, HOSPITAL role |
| Organization verification workflow | Partial | Admin volunteer verification exists; org-level verification flow is minimal |

## Platform

| Feature | Status | Notes |
|---|---|---|
| Auth (register/login/refresh/logout) | Built | JWT; hardening fixes in PR #26 (A5-A7) |
| Roles and permissions | Built | 9 seeded roles; see `contracts/ROLE_PERMISSION_MATRIX.md` |
| Admin console APIs | Built | Overview, users, volunteer verify, audit logs |
| Audit logging | Built | `audit_logs` table + admin read |
| Analytics dashboard | Built | EMS/ADMIN/VOLUNTEER |
| Training (courses/lessons/results) | Built | `training` module |
| Maps / location | Partial | PostGIS columns and AED map; ETA is straight-line (A14); no live traffic; no fabricated data allowed |
| Flutter mobile app | Partial | Source complete-looking; NOT compiled or tested in audit (no Flutter SDK) |
| Angular web dashboard | Built | Build + 4 unit tests VERIFIED-RUN |
| CI pipeline | Not built | #10, #13 |
