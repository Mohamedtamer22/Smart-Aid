# Smart Aid — Database & Schema Contract (Reconciled Live State, V1–V10)

**Database Engine:** PostgreSQL 18 + PostGIS + `pgcrypto` (`127.0.0.1:5432/smartaid`)  
**Migration Engine:** Flyway (strictly forward-only; `spring.jpa.hibernate.ddl-auto: validate`)  
**Verified Live State (2026-12-04):** **55 PostgreSQL tables** in `public` = **53 application tables** (`V1`–`V10`) + `flyway_schema_history` (`10` applied rows) + `spatial_ref_sys`.

---

## 1. Mandatory Immutability & Data Preservation Rules (`AGENTS.md` #1 & `SPEC.md` §3.1)

1. **Never Destroy Live Data:** Never run `DROP`, `TRUNCATE`, or destructive resets on `smartaid` (`214` users, `108` incidents, `2,186` notifications, `13` blood_requests, `12` medicine_orders, `11` lab_appointments, `11` provider_appointments, `7` medical_handovers, `13` medical_deliveries, `1` disaster_mode_state).
2. **Immutable Applied Migrations:** `V1` through `V10__unified_notifications_and_healthcare_workflows.sql` are applied and checksummed in `flyway_schema_history` (`V10` checksum `-1029373509`, `success=t`). **Never edit `V1`–`V10`.**
   - Duplicate `V9__notification_unread_index.sql` was removed and folded into `V10`.
   - Any unforeseen additive DDL change MUST be authored as `V11__*.sql` using `IF NOT EXISTS`, preserving all existing live rows (`medicine_orders.order_status` includes `DISPENSED`/`CONFIRMED`; `blood_requests.status` includes `ALLOCATED`/`DISPATCHED`).

---

## 2. Applied Flyway Migration Ledger (`V1`–`V10`)

| Migration | Scope & Tables Added |
|---|---|
| `V1__initial_schema.sql` | 28 core tables, `smartaid_set_geography()`, 6 PostGIS `GEOGRAPHY(POINT, 4326)` triggers |
| `V2__reference_data.sql` | Reference `roles` (`USER`, `VOLUNTEER`, `EMS`, `ADMIN`), `emergency_types` (`MEDICAL`, `CARDIAC`, `TRAUMA`, `ACCIDENT`, `OTHER`), `system_settings` weights |
| `V3__volunteer_response_workflow.sql` | `emergency_responses` `arrived_at`/`updated_at`, `MissionStatus` CHECK, volunteer index |
| `V4__align_emergency_response_eta_type.sql` | Aligns `emergency_responses.eta_minutes` to `INTEGER` |
| `V5__align_hospital_congestion_type.sql` | Aligns `hospitals.estimated_congestion` to `INTEGER` |
| `V6__account_registration_paths.sql` | Inserts `HOSPITAL` role; creates `hospital_partner_requests` (#29) |
| `V7__incident_idempotency.sql` | Creates `incident_idempotency_keys` (#30) with `UNIQUE(reporter_id, request_key)` |
| `V8__connected_healthcare_and_multi_responder.sql` | Multi-responder `emergency_responses` (`task_type`, `task_notes`), 4 roles (`PHARMACIST`, `LAB_STAFF`, `BLOOD_BANK_STAFF`, `DOCTOR`), 14 healthcare tables (#31–#44) |
| `V9__map_disaster_persistence_and_spatial_alignment.sql` | Creates `disaster_mode_state` (#45), START `triage_tag` columns on `incidents`, PostGIS `GEOGRAPHY(POINT, 4326)` + GiST + triggers on `pharmacies`, `blood_banks`, `laboratories`, `medical_providers` |
| `V10__unified_notifications_and_healthcare_workflows.sql` | Creates 8 tables (#46–#53), folds `idx_notifications_unread`, widens `chk_notifications_type` (36 values), adds incident binding, org ownership/verification, blood request stock-deduction guard, pharmacy Rx/catalog columns, and lab catalog/result columns |

---

## 3. Complete 53 Application Tables Inventory

### 3.1 Baseline Tables (`V1`–`V9` — 45 Tables)
- **Identity, Auth & Governance (6):** `roles` (9 seeded codes), `users`, `user_roles`, `refresh_tokens`, `hospital_partner_requests` (`V10` adds `hospital_id`, `reviewed_by`, `reviewed_at`, `review_notes`, `latitude`, `longitude`), `audit_logs` (`metadata JSONB`).
- **Profile & Config (3):** `medical_profiles`, `emergency_contacts`, `system_settings` (`smart_dispatch.weights`, `smart_er.weights`).
- **Emergency SOS, Triage, Disaster & Dispatch (11):** `emergency_types`, `incidents` (`V9` `triage_tag`, `V10` `assigned_hospital_id`, `assigned_ambulance_id`, `assigned_doctor_id`, `eta_to_scene_minutes`, `eta_to_hospital_minutes`), `incident_status_history`, `triage_assessments`, `incident_idempotency_keys`, `disaster_mode_state`, `volunteer_profiles`, `skills`, `volunteer_skills`, `certifications`, `volunteer_certifications`.
- **Hospitals, Fleet, AEDs & Responses (7):** `hospitals` (`V10` `er_beds_available`, `icu_beds_available`, `total_er_beds`, `total_icu_beds`), `hospital_specialties`, `hospital_resources`, `ambulances`, `ambulance_tracking`, `emergency_responses`, `aed_devices`.
- **Notifications & Training (4):** `notifications` (`V10` adds `idx_notifications_unread`, `event_key`, `uq_notifications_user_event_key`, `category`, `priority`, `entity_type`, `entity_id`, `action_route`, `payload`, `chk_notifications_type` with 36 values), `training_courses`, `training_lessons`, `training_results`.
- **Connected Healthcare Network (`V8` — 14):** `pharmacies`, `medicines`, `pharmacy_inventory`, `medicine_orders`, `blood_banks`, `blood_inventory`, `blood_requests`, `laboratories`, `lab_services`, `lab_appointments`, `medical_providers`, `provider_appointments`, `medical_deliveries`, `medical_handovers`.

### 3.2 `V10` New Tables (8 Tables: #46–#53)
1. **`notification_events`**: Transactional outbox (`event_key` UNIQUE, `event_type`, `category`, `aggregate_type`, `aggregate_id`, `actor_id`, `payload JSONB`, `processed_at`).
2. **`notification_deliveries`**: Per-recipient/channel delivery ledger (`IN_APP`, `WEBSOCKET`, `FCM`; status `PENDING`, `RETRYING`, `DELIVERED`, `FAILED`, `SKIPPED_NO_TOKEN`, `SKIPPED_OFFLINE`, `SKIPPED_PREFERENCE`; `attempt_count`, `next_retry_at`, `provider_message_id`, `last_error`; `UNIQUE(event_id, user_id, channel)`).
3. **`user_push_tokens`**: Device FCM token registry (`platform` `ANDROID`/`IOS`/`WEB`, `fcm_token` UNIQUE, `active`).
4. **`user_notification_preferences`**: Per-user `push_enabled`, `emergency_sound_enabled`, `emergency_vibration_enabled`, `quiet_hours_enabled` *(never suppresses `CRITICAL`)*, category toggles (`blood_donation_alerts_enabled`, `pharmacy_alerts_enabled`, `lab_alerts_enabled`).
5. **`blood_donor_profiles`**: Opt-in donor registry (`reported_blood_group`, `available`, `last_donation_date`, `location GEOGRAPHY(POINT,4326)` + `trg_blood_donor_geography`, `eligibility_disclaimer_accepted`).
6. **`blood_donation_offers`**: Donor pledges & appointments (`donor_user_id`, `blood_bank_id`, `blood_request_id`, `reported_blood_group`, `units_offered` `1..2`, `status`, `appointment_at`, `verified_by`).
7. **`medicine_donations`**: Pharmacy-mediated medicine lots (`pharmacy_id NOT NULL`, `quantity`, `allocated_quantity` `0..quantity`, `expiry_date`, `sealed_packaging_confirmed`, `is_prescription_medicine`, `status` including `EXPIRED_BLOCKED`, `reviewed_by`).
8. **`medicine_assistance_requests`**: Beneficiary requests (`beneficiary_user_id`, `pharmacy_id`, `quantity_requested`, `prescription_reference`, `status`, `allocated_donation_id -> medicine_donations`).

---

## 4. Spatial, Concurrency & Demo Ownership Rules

1. **PostGIS Triggers (`SRID 4326`):** `smartaid_set_geography()` updates `location GEOGRAPHY(POINT, 4326)` on `INSERT` / `UPDATE OF latitude, longitude` across all spatial tables (`incidents`, `volunteer_profiles`, `hospitals`, `ambulances`, `ambulance_tracking`, `aed_devices`, `pharmacies`, `blood_banks`, `laboratories`, `medical_providers`, `blood_donor_profiles`), indexed via `GiST`.
2. **Deadlock-Free Locking Order:**
   - Multi-responder dispatch locks `incidents` -> `volunteer_profiles` sorted ascending by `user_id` UUID (`SELECT ... FOR UPDATE`).
   - Inventory/donation mutations acquire `PESSIMISTIC_WRITE` (`SELECT ... FOR UPDATE`) on `blood_inventory`, `pharmacy_inventory`, and `medicine_donations` (with `REQUIRES_NEW` tx persistence when transitioning expired donations to `EXPIRED_BLOCKED` before throwing `409 DONATION_EXPIRED`).
3. **Advisory Idempotency Lock:** `incident_idempotency_keys` uses `pg_advisory_xact_lock(hashtext(reporterId || ':' || requestKey))`.
4. **Demo Ownership Synchronization (`DemoOrganizationLinkSynchronizer`):** Non-destructively links the 5 primary demo accounts (`demo.hospital`, `demo.pharmacist`, `demo.bloodbank`, `demo.lab`, `demo.doctor`) to their `DEMO • ...` facilities when `owner_user_id` / `hospital_id` is null, ensuring strict tenant ownership checks pass in demo/E2E sessions without altering non-demo records.
