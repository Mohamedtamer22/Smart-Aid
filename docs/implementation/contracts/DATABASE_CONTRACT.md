# Database contract

Verified: migrations V1-V8 applied in order to PostgreSQL 16.10 + PostGIS (fresh DB, `postgis` + `pgcrypto` extensions) on Dec 2, 2026 - all clean, 44 application tables (VERIFIED-RUN). PostgreSQL 16 + PostGIS is therefore a valid dev/test target. `database/bootstrap.sql` in the repo creates the `smartaid_user` role, `smartaid` database and the same two extensions.

## Rules
- Migrations are forward-only. Never edit an applied migration; add a new `V{n}__*.sql`.
- V9 (`notification_unread_index`) exists only on the closed `fixes/smartaid-review` branch. If that branch is not revived, the next migration on `main` may reuse V9; if it is revived, use V10. Check branch state before numbering.
- Enum-like columns use CHECK constraints (e.g. `notifications.type`); adding a value requires a new migration altering the constraint.

## Tables (44, from the live verification)
aed_devices, ambulance_tracking, ambulances, audit_logs, blood_banks, blood_inventory, blood_requests, certifications, emergency_contacts, emergency_responses, emergency_types, hospital_partner_requests, hospital_resources, hospital_specialties, hospitals, incident_idempotency_keys, incident_status_history, incidents, lab_appointments, lab_services, laboratories, medical_deliveries, medical_handovers, medical_profiles, medical_providers, medicine_orders, medicines, notifications, pharmacies, pharmacy_inventory, provider_appointments, refresh_tokens, roles, skills, system_settings, training_courses, training_lessons, training_results, triage_assessments, user_roles, users, volunteer_certifications, volunteer_profiles, volunteer_skills
(PostGIS adds `spatial_ref_sys`.)

## Key schema notes
- `notifications(id uuid PK default gen_random_uuid(), user_id uuid FK -> users ON DELETE CASCADE, type varchar(40) CHECK (...7 values...), title varchar(160), body varchar(1000), read_at timestamptz, created_at timestamptz default now())`. Index: `(user_id, created_at DESC)`.
- `incident_idempotency_keys` backs the optional incident idempotency (A12).
- `incident_status_history` records transitions; `emergency_responses` (V8) backs multi-responder.
- The V8 healthcare tables (blood, pharmacy, lab, provider, delivery, handover) already exist - reuse them; do not recreate (per the master directive).
- No table holds disaster mode state (A2) or notification delivery attempts / outbox (planned, see `NOTIFICATION_ROUTING.md`).
