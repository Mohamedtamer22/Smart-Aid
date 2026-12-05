# Smart Aid — Database Schema & Entity-Relationship Contract

**Database Engine:** PostgreSQL 18 + PostGIS + `pgcrypto` (`127.0.0.1:5432/smartaid`)  
**Migration Tool:** Flyway (strictly forward-only; Hibernate `spring.jpa.hibernate.ddl-auto: validate`)  
**Rule (`AGENTS.md` §1):** Never execute `DROP`, `TRUNCATE`, or destructive data resets on live `smartaid` data (`214` users, `108` incidents, `2,186` notifications). Never edit already-applied migrations `V1` through `V9__map_disaster_persistence_and_spatial_alignment.sql`.

---

## 1. Migration Status & Duplicate `V9` Blocker Resolution

| Migration File | Status on Live DB | Summary of Changes | Action Required in Phase 2 |
| :--- | :---: | :--- | :--- |
| `V1__initial_schema.sql` | **Applied** | 28 core tables, `smartaid_set_geography()` trigger function, 6 PostGIS `GEOGRAPHY(POINT,4326)` triggers | **Preserve untouched** |
| `V2__reference_data.sql` | **Applied** | Reference `roles` (`USER`, `VOLUNTEER`, `EMS`, `ADMIN`), `emergency_types` (5 codes), `system_settings` weights | **Preserve untouched** |
| `V3__volunteer_response_workflow.sql` | **Applied** | `emergency_responses` `arrived_at`/`updated_at`, `MissionStatus` CHECK, volunteer index | **Preserve untouched** |
| `V4__align_emergency_response_eta_type.sql` | **Applied** | Aligns `emergency_responses.eta_minutes` to `INTEGER` | **Preserve untouched** |
| `V5__align_hospital_congestion_type.sql` | **Applied** | Aligns `hospitals.estimated_congestion` to `INTEGER` | **Preserve untouched** |
| `V6__account_registration_paths.sql` | **Applied** | Inserts `HOSPITAL` role; creates `hospital_partner_requests` (#29) | **Preserve untouched** |
| `V7__incident_idempotency.sql` | **Applied** | Creates `incident_idempotency_keys` (#30) with `(reporter_id, request_key)` unique key | **Preserve untouched** |
| `V8__connected_healthcare_and_multi_responder.sql` | **Applied** | Multi-responder `emergency_responses` (`task_type`, `task_notes`), 4 roles (`PHARMACIST`, `LAB_STAFF`, `BLOOD_BANK_STAFF`, `DOCTOR`), 14 healthcare tables (#31–#44) | **Preserve untouched** |
| `V9__map_disaster_persistence_and_spatial_alignment.sql` | **Applied** | Creates `disaster_mode_state` (#45), START `triage_tag` columns on `incidents`, PostGIS `GEOGRAPHY(POINT,4326)` + GiST + triggers on `pharmacies`, `blood_banks`, `laboratories`, `medical_providers` | **Preserve untouched** |
| `V9__notification_unread_index.sql` | **Staged CONFLICT** | Contains `CREATE INDEX IF NOT EXISTS idx_notifications_unread ON notifications (user_id, created_at DESC) WHERE read_at IS NULL;` | **REMOVE duplicate file in Phase 2** and fold `idx_notifications_unread` into `V10` |
| `V10__unified_notifications_and_healthcare_workflows.sql` | **Planned (Phase 2)** | 8 new tables (#46–#53), folded `idx_notifications_unread`, additive columns, constraints, and GiST/lookup indexes | **Author & apply in Phase 2 (`P2-01`)** |

**Table Count Verification:** Live PostgreSQL `public` schema currently holds **47 tables** = **45 application tables** (`V1`–`V9`) + `flyway_schema_history` + PostGIS `spatial_ref_sys`. After `V10`, the schema will contain **53 application tables** (**55 total**).

---

## 2. Complete Baseline Inventory (`V1`–`V9` — 45 Application Tables)

### 2.1 Identity, Access Control & Governance (6 Tables)
1. **`roles`** (`V1`, `V2`, `V6`, `V8`): `id SMALLSERIAL PK`, `code VARCHAR(32) UNIQUE` (9 seeded codes: `USER`, `VOLUNTEER`, `EMS`, `ADMIN`, `HOSPITAL`, `PHARMACIST`, `LAB_STAFF`, `BLOOD_BANK_STAFF`, `DOCTOR`), `created_at`.
2. **`users`** (`V1`): `id UUID PK`, `email VARCHAR(254) UNIQUE`, `password_hash`, `display_name VARCHAR(120)`, `enabled BOOLEAN DEFAULT TRUE`, `created_at`, `updated_at`. Index: `idx_users_email`.
3. **`user_roles`** (`V1`): `PK(user_id -> users, role_id -> roles)`.
4. **`refresh_tokens`** (`V1`): `id UUID PK`, `user_id -> users`, `token_hash VARCHAR(64) UNIQUE`, `expires_at`, `revoked_at`, `created_at`. Index: `idx_refresh_tokens_user`.
5. **`hospital_partner_requests`** (`V6`): `id UUID PK`, `user_id UUID UNIQUE -> users`, `organization_name VARCHAR(160)`, `registration_number VARCHAR(100)`, `status VARCHAR(20) CHECK ('PENDING','APPROVED','DECLINED')`, `created_at`, `updated_at`. Index: `idx_hospital_partner_requests_status`.
6. **`audit_logs`** (`V1`): `id UUID PK`, `actor_id -> users`, `action VARCHAR(80)`, `entity_type VARCHAR(80)`, `entity_id UUID`, `trace_id VARCHAR(64)`, `metadata JSONB DEFAULT '{}'`, `created_at`. Index: `idx_audit_entity`.

### 2.2 Citizen Medical Profile & Configuration (3 Tables)
7. **`medical_profiles`** (`V1`): `user_id UUID PK -> users`, `blood_type VARCHAR(8)`, `allergies TEXT`, `medications TEXT`, `emergency_notes TEXT`, `sharing_consent BOOLEAN`, `updated_at`.
8. **`emergency_contacts`** (`V1`): `id UUID PK`, `user_id -> users`, `full_name VARCHAR(120)`, `relationship VARCHAR(80)`, `phone VARCHAR(32)`, `is_primary BOOLEAN`, `created_at`.
9. **`system_settings`** (`V1`, `V2`): `setting_key VARCHAR(100) PK`, `setting_value JSONB`, `updated_at`. Seeded: `smart_dispatch.weights`, `smart_er.weights`.

### 2.3 Emergency SOS, Triage, Disaster & Dispatch (11 Tables)
10. **`emergency_types`** (`V1`, `V2`): `id SMALLSERIAL PK`, `code VARCHAR(40) UNIQUE` (`MEDICAL`, `CARDIAC`, `TRAUMA`, `ACCIDENT`, `OTHER`), `label VARCHAR(100)`.
11. **`incidents`** (`V1`, `V9`): `id UUID PK`, `reporter_id -> users`, `emergency_type_id -> emergency_types`, `source VARCHAR(20) CHECK`, `status VARCHAR(32) CHECK` (10 states), `priority VARCHAR(16) CHECK`, `latitude`, `longitude`, `location GEOGRAPHY(POINT,4326)`, `notes VARCHAR(1000)`, `triage_tag VARCHAR(16) CHECK ('RED','YELLOW','GREEN','BLACK')`, `triage_notes VARCHAR(500)`, `triage_updated_by -> users`, `triage_updated_at`, `created_at`, `updated_at`. Indexes: `idx_incidents_reporter`, `idx_incidents_status`, `idx_incidents_location` (GiST), `idx_incidents_triage_tag`. Trigger: `trg_incident_geography`.
12. **`incident_status_history`** (`V1`): `id UUID PK`, `incident_id -> incidents`, `from_status`, `to_status`, `actor_id -> users`, `reason VARCHAR(500)`, `created_at`. Index: `idx_status_history_incident`.
13. **`triage_assessments`** (`V1`): `id UUID PK`, `incident_id UUID UNIQUE -> incidents`, `conscious`, `breathing`, `severe_bleeding`, `chest_pain`, `fall_occurred`, `traffic_accident`, `summary VARCHAR(1000)`, `rule_version VARCHAR(32)`, `created_at`.
14. **`incident_idempotency_keys`** (`V7`): `id UUID PK`, `reporter_id -> users`, `request_key VARCHAR(128)`, `request_fingerprint VARCHAR(64)`, `incident_id -> incidents`, `created_at`. `UNIQUE(reporter_id, request_key)`.
15. **`disaster_mode_state`** (`V9`): `id SMALLINT PK DEFAULT 1 CHECK (id = 1)`, `active BOOLEAN`, `disaster_type`, `disaster_level`, `affected_area`, `center_lat`, `center_lng`, `radius_km`, `notes`, `activated_by -> users`, `activated_at`, `deactivated_at`, `updated_at`.
16. **`volunteer_profiles`** (`V1`): `user_id UUID PK -> users`, `verified`, `available`, `latitude`, `longitude`, `location GEOGRAPHY(POINT,4326)`, `updated_at`. Indexes: `idx_volunteers_available`, `idx_volunteers_location` (GiST). Trigger: `trg_volunteer_geography`.
17. **`skills`** (`V1`): `id SMALLSERIAL PK`, `code VARCHAR(64) UNIQUE`, `label VARCHAR(120)`.
18. **`volunteer_skills`** (`V1`): `PK(volunteer_id -> volunteer_profiles, skill_id -> skills)`.
19. **`certifications`** (`V1`): `id SMALLSERIAL PK`, `code VARCHAR(64) UNIQUE`, `label VARCHAR(120)`.
20. **`volunteer_certifications`** (`V1`): `PK(volunteer_id -> volunteer_profiles, certification_id -> certifications)`, `verified_at`, `expires_at`.

### 2.4 Hospitals, Fleet, AEDs & Multi-Responder Responses (7 Tables)
21. **`hospitals`** (`V1`, `V5`): `id UUID PK`, `name VARCHAR(160) UNIQUE`, `latitude`, `longitude`, `location GEOGRAPHY(POINT,4326)`, `verified`, `estimated_congestion INTEGER CHECK (0..100)`, `updated_at`. Index: `idx_hospitals_location` (GiST). Trigger: `trg_hospital_geography`.
22. **`hospital_specialties`** (`V1`): `PK(hospital_id -> hospitals, specialty VARCHAR(80))`, `verified`.
23. **`hospital_resources`** (`V1`): `PK(hospital_id -> hospitals, resource_code VARCHAR(80))`, `available`, `verified_at`.
24. **`ambulances`** (`V1`): `id UUID PK`, `call_sign VARCHAR(50) UNIQUE`, `status VARCHAR(20) CHECK`, `latitude`, `longitude`, `location GEOGRAPHY(POINT,4326)`, `updated_at`. Index: `idx_ambulances_location` (GiST). Trigger: `trg_ambulance_geography`.
25. **`ambulance_tracking`** (`V1`): `id UUID PK`, `ambulance_id -> ambulances`, `latitude`, `longitude`, `location GEOGRAPHY(POINT,4326)`, `recorded_at`. Index: `idx_ambulance_tracking_vehicle`. Trigger: `trg_tracking_geography`.
26. **`emergency_responses`** (`V1`, `V3`, `V4`, `V8`): `id UUID PK`, `incident_id -> incidents`, `volunteer_id -> volunteer_profiles`, `ambulance_id -> ambulances`, `response_status VARCHAR(32) CHECK ('ACCEPTED','ARRIVED','COMPLETED','CANCELLED')`, `task_type VARCHAR(64) DEFAULT 'PRIMARY_RESPONSE'`, `task_notes TEXT`, `eta_minutes INTEGER`, `accepted_at`, `arrived_at`, `completed_at`, `created_at`, `updated_at`. Constraint: `uq_emergency_responses_incident_volunteer`. Indexes: `idx_responses_incident`, `idx_emergency_responses_volunteer_active`.
27. **`aed_devices`** (`V1`): `id UUID PK`, `resource_type CHECK ('AED','FIRST_AID','OTHER_APPROVED_RESOURCE')`, `label VARCHAR(160)`, `latitude`, `longitude`, `location GEOGRAPHY(POINT,4326)`, `availability_status`, `verified`, `updated_at`. Index: `idx_aed_location` (GiST). Trigger: `trg_aed_geography`.

### 2.5 Notifications & Training (4 Tables)
28. **`notifications`** (`V1`): `id UUID PK`, `user_id -> users`, `type VARCHAR(40) CHECK` (7 baseline types), `title VARCHAR(160)`, `body VARCHAR(1000)`, `read_at`, `created_at`. Index: `idx_notifications_user`.
29. **`training_courses`** (`V1`): `id UUID PK`, `title VARCHAR(160)`, `description TEXT`, `is_mock_content BOOLEAN`.
30. **`training_lessons`** (`V1`): `id UUID PK`, `course_id -> training_courses`, `title VARCHAR(160)`, `content TEXT`, `sort_order SMALLINT`.
31. **`training_results`** (`V1`): `id UUID PK`, `user_id -> users`, `course_id -> training_courses`, `score NUMERIC(5,2)`, `completed_at`. `UNIQUE(user_id, course_id)`.

### 2.6 Connected Healthcare Network (`V8` + `V9` Spatial Alignment — 14 Tables)
32. **`pharmacies`** (`V8`, `V9`): `id UUID PK`, `name`, `address`, `latitude`, `longitude`, `location GEOGRAPHY(POINT,4326)` (GiST + `trg_pharmacy_geography`), `phone`, `opening_hours`, `verified`, `emergency_supplies_available`, `created_at`, `updated_at`.
33. **`medicines`** (`V8`): `id UUID PK`, `name`, `active_ingredient`, `dosage_form`, `is_emergency_supply`, `prescription_required`, `created_at`.
34. **`pharmacy_inventory`** (`V8`): `id UUID PK`, `pharmacy_id -> pharmacies`, `medicine_id -> medicines`, `stock_quantity INT`, `unit_price NUMERIC(10,2)`, `updated_at`. `UNIQUE(pharmacy_id, medicine_id)`.
35. **`medicine_orders`** (`V8`): `id UUID PK`, `user_id -> users`, `pharmacy_id -> pharmacies`, `medicine_id -> medicines`, `quantity INT`, `order_status VARCHAR(32)`, `delivery_requested BOOLEAN`, `delivery_address`, `created_at`, `updated_at`.
36. **`blood_banks`** (`V8`, `V9`): `id UUID PK`, `name`, `address`, `latitude`, `longitude`, `location GEOGRAPHY(POINT,4326)` (GiST + `trg_blood_bank_geography`), `phone`, `verified`, `created_at`, `updated_at`.
37. **`blood_inventory`** (`V8`): `id UUID PK`, `blood_bank_id -> blood_banks`, `blood_group VARCHAR(8)`, `units_available INT`, `updated_at`. `UNIQUE(blood_bank_id, blood_group)`.
38. **`blood_requests`** (`V8`): `id UUID PK`, `requester_id -> users`, `blood_bank_id -> blood_banks`, `incident_id -> incidents`, `blood_group`, `units_requested INT`, `urgency`, `status`, `created_at`, `updated_at`.
39. **`laboratories`** (`V8`, `V9`): `id UUID PK`, `name`, `address`, `latitude`, `longitude`, `location GEOGRAPHY(POINT,4326)` (GiST + `trg_laboratory_geography`), `phone`, `verified`, `created_at`, `updated_at`.
40. **`lab_services`** (`V8`): `id UUID PK`, `laboratory_id -> laboratories`, `service_name`, `category`, `turnaround_hours INT`, `price NUMERIC(10,2)`.
41. **`lab_appointments`** (`V8`): `id UUID PK`, `user_id -> users`, `laboratory_id -> laboratories`, `lab_service_id -> lab_services`, `scheduled_at`, `status`, `result_summary TEXT`, `created_at`, `updated_at`.
42. **`medical_providers`** (`V8`, `V9`): `id UUID PK`, `name`, `provider_type`, `specialty`, `address`, `latitude`, `longitude`, `location GEOGRAPHY(POINT,4326)` (GiST + `trg_medical_provider_geography`), `phone`, `verified`, `telemedicine_enabled`, `created_at`, `updated_at`.
43. **`provider_appointments`** (`V8`): `id UUID PK`, `user_id -> users`, `provider_id -> medical_providers`, `scheduled_at`, `appointment_type`, `status`, `chief_complaint`, `created_at`, `updated_at`.
44. **`medical_deliveries`** (`V8`): `id UUID PK`, `order_id -> medicine_orders`, `tracking_code VARCHAR(64) UNIQUE`, `courier_name`, `courier_phone`, `delivery_status`, `eta_minutes INT`, `pickup_address`, `delivery_address`, `delivered_at`, `created_at`, `updated_at`.
45. **`medical_handovers`** (`V8`): `id UUID PK`, `incident_id -> incidents`, `ems_responder_id -> users`, `receiving_hospital_id -> hospitals`, `receiving_staff_name`, `triage_summary`, `vital_signs`, `interventions_administered`, `allergy_alerts`, `medication_notes`, `handover_status`, `transferred_at`, `acknowledged_at`, `created_at`.

---

## 3. Target Additive `V10__unified_notifications_and_healthcare_workflows.sql` Specification

All `V10` changes are **strictly additive** (`CREATE TABLE IF NOT EXISTS`, `ALTER TABLE ... ADD COLUMN IF NOT EXISTS`, constraint replacement only to widen enum `CHECK` lists while keeping all existing values valid).

### 3.1 New Tables (8 Tables: #46–#53)

#### A. Unified Notification Outbox, Delivery, Push Tokens & Preferences
1. **`notification_events`** (Transactional Outbox)
   - `id UUID PRIMARY KEY DEFAULT gen_random_uuid()`
   - `event_key VARCHAR(160) NOT NULL UNIQUE` — deterministic idempotency key (e.g. `SOS_CREATED:<incidentId>:v1`)
   - `event_type VARCHAR(64) NOT NULL` — canonical routing event code (see `NOTIFICATION_ROUTING_MATRIX.md`)
   - `category VARCHAR(32) NOT NULL CHECK (category IN ('EMERGENCY','DISASTER','BLOOD','PHARMACY','LAB','PROVIDER','SYSTEM'))`
   - `aggregate_type VARCHAR(64) NOT NULL` — e.g. `INCIDENT`, `BLOOD_REQUEST`, `MEDICINE_ORDER`, `LAB_APPOINTMENT`
   - `aggregate_id UUID`
   - `actor_id UUID REFERENCES users(id) ON DELETE SET NULL`
   - `payload JSONB NOT NULL DEFAULT '{}'::jsonb`
   - `processed_at TIMESTAMPTZ`
   - `created_at TIMESTAMPTZ NOT NULL DEFAULT now()`
   - Indexes: `idx_notification_events_unprocessed ON notification_events(created_at) WHERE processed_at IS NULL`, `idx_notification_events_aggregate ON notification_events(aggregate_type, aggregate_id)`.

2. **`notification_deliveries`** (Channel Delivery & Retry State)
   - `id UUID PRIMARY KEY DEFAULT gen_random_uuid()`
   - `event_id UUID NOT NULL REFERENCES notification_events(id) ON DELETE CASCADE`
   - `notification_id UUID REFERENCES notifications(id) ON DELETE SET NULL`
   - `user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE`
   - `channel VARCHAR(24) NOT NULL CHECK (channel IN ('IN_APP','WEBSOCKET','FCM'))`
   - `status VARCHAR(32) NOT NULL CHECK (status IN ('PENDING','RETRYING','DELIVERED','FAILED','SKIPPED_NO_TOKEN','SKIPPED_OFFLINE','SKIPPED_PREFERENCE'))`
   - `attempt_count INTEGER NOT NULL DEFAULT 0 CHECK (attempt_count >= 0)`
   - `next_retry_at TIMESTAMPTZ`
   - `last_attempt_at TIMESTAMPTZ`
   - `delivered_at TIMESTAMPTZ`
   - `provider_message_id VARCHAR(200)`
   - `last_error VARCHAR(500)`
   - `created_at TIMESTAMPTZ NOT NULL DEFAULT now()`
   - Constraints & Indexes: `CONSTRAINT uq_notification_delivery_recipient_channel UNIQUE (event_id, user_id, channel)`, `idx_notification_deliveries_retry ON notification_deliveries(next_retry_at) WHERE status IN ('PENDING','RETRYING')`.

3. **`user_push_tokens`** (FCM Device Registry)
   - `id UUID PRIMARY KEY DEFAULT gen_random_uuid()`
   - `user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE`
   - `platform VARCHAR(16) NOT NULL CHECK (platform IN ('ANDROID','IOS','WEB'))`
   - `fcm_token VARCHAR(512) NOT NULL UNIQUE`
   - `device_id VARCHAR(128)`
   - `app_version VARCHAR(32)`
   - `active BOOLEAN NOT NULL DEFAULT TRUE`
   - `last_seen_at TIMESTAMPTZ NOT NULL DEFAULT now()`
   - `created_at TIMESTAMPTZ NOT NULL DEFAULT now()`
   - `updated_at TIMESTAMPTZ NOT NULL DEFAULT now()`
   - Index: `idx_user_push_tokens_active ON user_push_tokens(user_id) WHERE active = TRUE`.

4. **`user_notification_preferences`** (Sound / Vibration / Category Preferences)
   - `user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE`
   - `push_enabled BOOLEAN NOT NULL DEFAULT TRUE`
   - `emergency_sound_enabled BOOLEAN NOT NULL DEFAULT TRUE`
   - `emergency_vibration_enabled BOOLEAN NOT NULL DEFAULT TRUE`
   - `quiet_hours_enabled BOOLEAN NOT NULL DEFAULT FALSE` *(never suppresses `CRITICAL` emergency SOS alerts)*
   - `quiet_hours_start TIME`
   - `quiet_hours_end TIME`
   - `blood_donation_alerts_enabled BOOLEAN NOT NULL DEFAULT TRUE`
   - `pharmacy_alerts_enabled BOOLEAN NOT NULL DEFAULT TRUE`
   - `lab_alerts_enabled BOOLEAN NOT NULL DEFAULT TRUE`
   - `updated_at TIMESTAMPTZ NOT NULL DEFAULT now()`

#### B. Blood Donation Profiles & Offers
5. **`blood_donor_profiles`**
   - `user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE`
   - `reported_blood_group VARCHAR(8) NOT NULL CHECK (reported_blood_group IN ('A+','A-','B+','B-','AB+','AB-','O+','O-'))`
   - `available BOOLEAN NOT NULL DEFAULT FALSE`
   - `last_donation_date DATE`
   - `latitude DOUBLE PRECISION CHECK (latitude IS NULL OR latitude BETWEEN -90 AND 90)`
   - `longitude DOUBLE PRECISION CHECK (longitude IS NULL OR longitude BETWEEN -180 AND 180)`
   - `location GEOGRAPHY(POINT, 4326)`
   - `eligibility_disclaimer_accepted BOOLEAN NOT NULL DEFAULT FALSE`
   - `notes VARCHAR(500)`
   - `created_at TIMESTAMPTZ NOT NULL DEFAULT now()`
   - `updated_at TIMESTAMPTZ NOT NULL DEFAULT now()`
   - Indexes & Trigger: `idx_blood_donor_match ON blood_donor_profiles(available, reported_blood_group)`, `idx_blood_donor_location ON blood_donor_profiles USING GIST(location)`, `trg_blood_donor_geography` calling `smartaid_set_geography()`.

6. **`blood_donation_offers`**
   - `id UUID PRIMARY KEY DEFAULT gen_random_uuid()`
   - `donor_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE`
   - `blood_bank_id UUID REFERENCES blood_banks(id) ON DELETE SET NULL`
   - `blood_request_id UUID REFERENCES blood_requests(id) ON DELETE SET NULL`
   - `reported_blood_group VARCHAR(8) NOT NULL CHECK (reported_blood_group IN ('A+','A-','B+','B-','AB+','AB-','O+','O-'))`
   - `units_offered INTEGER NOT NULL DEFAULT 1 CHECK (units_offered BETWEEN 1 AND 2)`
   - `status VARCHAR(32) NOT NULL DEFAULT 'OFFERED' CHECK (status IN ('OFFERED','SCHEDULED','SCREENING_PENDING','COMPLETED','DEFERRED','CANCELLED'))`
   - `appointment_at TIMESTAMPTZ`
   - `staff_notes VARCHAR(500)`
   - `verified_by UUID REFERENCES users(id) ON DELETE SET NULL`
   - `created_at TIMESTAMPTZ NOT NULL DEFAULT now()`
   - `updated_at TIMESTAMPTZ NOT NULL DEFAULT now()`
   - Indexes: `idx_blood_offers_donor ON blood_donation_offers(donor_user_id, created_at DESC)`, `idx_blood_offers_bank_status ON blood_donation_offers(blood_bank_id, status)`.

#### C. Pharmacy-Verified Medicine Donations & Beneficiary Assistance
7. **`medicine_donations`** (All donations route strictly through a verified `pharmacy_id`; no P2P prescription or expired transfer)
   - `id UUID PRIMARY KEY DEFAULT gen_random_uuid()`
   - `donor_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE`
   - `pharmacy_id UUID NOT NULL REFERENCES pharmacies(id) ON DELETE CASCADE`
   - `medicine_id UUID REFERENCES medicines(id) ON DELETE SET NULL`
   - `medicine_name VARCHAR(160) NOT NULL`
   - `active_ingredient VARCHAR(160)`
   - `dosage_form VARCHAR(64)`
   - `strength VARCHAR(64)`
   - `quantity INTEGER NOT NULL CHECK (quantity > 0)`
   - `allocated_quantity INTEGER NOT NULL DEFAULT 0 CHECK (allocated_quantity >= 0 AND allocated_quantity <= quantity)`
   - `batch_number VARCHAR(64)`
   - `expiry_date DATE NOT NULL`
   - `sealed_packaging_confirmed BOOLEAN NOT NULL DEFAULT FALSE`
   - `is_prescription_medicine BOOLEAN NOT NULL DEFAULT FALSE`
   - `status VARCHAR(32) NOT NULL DEFAULT 'SUBMITTED' CHECK (status IN ('SUBMITTED','INSPECTION_SCHEDULED','APPROVED_STOCKED','ALLOCATED','REJECTED','EXPIRED_BLOCKED'))`
   - `rejection_reason VARCHAR(500)`
   - `reviewed_by UUID REFERENCES users(id) ON DELETE SET NULL`
   - `reviewed_at TIMESTAMPTZ`
   - `created_at TIMESTAMPTZ NOT NULL DEFAULT now()`
   - `updated_at TIMESTAMPTZ NOT NULL DEFAULT now()`
   - Indexes: `idx_medicine_donations_pharmacy_status ON medicine_donations(pharmacy_id, status, created_at DESC)`, `idx_medicine_donations_donor ON medicine_donations(donor_user_id, created_at DESC)`.

8. **`medicine_assistance_requests`**
   - `id UUID PRIMARY KEY DEFAULT gen_random_uuid()`
   - `beneficiary_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE`
   - `pharmacy_id UUID REFERENCES pharmacies(id) ON DELETE SET NULL`
   - `medicine_id UUID REFERENCES medicines(id) ON DELETE SET NULL`
   - `requested_medicine_name VARCHAR(160) NOT NULL`
   - `quantity_requested INTEGER NOT NULL DEFAULT 1 CHECK (quantity_requested > 0)`
   - `prescription_reference VARCHAR(500)`
   - `justification_notes VARCHAR(1000)`
   - `status VARCHAR(32) NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING','UNDER_REVIEW','ALLOCATED','READY_FOR_PICKUP','FULFILLED','REJECTED','CANCELLED'))`
   - `allocated_donation_id UUID REFERENCES medicine_donations(id) ON DELETE SET NULL`
   - `reviewed_by UUID REFERENCES users(id) ON DELETE SET NULL`
   - `review_notes VARCHAR(500)`
   - `created_at TIMESTAMPTZ NOT NULL DEFAULT now()`
   - `updated_at TIMESTAMPTZ NOT NULL DEFAULT now()`
   - Indexes: `idx_medicine_assistance_beneficiary ON medicine_assistance_requests(beneficiary_user_id, created_at DESC)`, `idx_medicine_assistance_status ON medicine_assistance_requests(pharmacy_id, status)`.

### 3.2 Additive Alterations on Existing Tables (`V10`)

| Table | Additive Columns / Constraints / Indexes | Purpose |
| :--- | :--- | :--- |
| **`notifications`** | **Folded Index:** `idx_notifications_unread ON notifications(user_id, created_at DESC) WHERE read_at IS NULL`<br>**Columns:** `event_key VARCHAR(160)`, `category VARCHAR(32) NOT NULL DEFAULT 'SYSTEM'`, `priority VARCHAR(16) NOT NULL DEFAULT 'NORMAL' CHECK (priority IN ('LOW','NORMAL','HIGH','CRITICAL'))`, `entity_type VARCHAR(64)`, `entity_id UUID`, `action_route VARCHAR(255)`, `payload JSONB NOT NULL DEFAULT '{}'::jsonb`<br>**Unique Dedup Index:** `uq_notifications_user_event_key ON notifications(user_id, event_key) WHERE event_key IS NOT NULL`<br>**Widened `type` CHECK:** Preserves all 7 existing types + adds unified event types (`SOS_CREATED`, `SOS_UPDATED`, `SOS_CANCELLED`, `VOLUNTEER_MATCHED`, `VOLUNTEER_ACCEPTED`, `VOLUNTEER_ARRIVED`, `VOLUNTEER_COMPLETED`, `EMS_ASSIGNED`, `AMBULANCE_ASSIGNED`, `HOSPITAL_ASSIGNED`, `DOCTOR_ASSIGNED`, `INCIDENT_STATUS_CHANGED`, `HANDOVER_CREATED`, `HANDOVER_ACKNOWLEDGED`, `DISASTER_MODE_ACTIVATED`, `DISASTER_MODE_DEACTIVATED`, `BLOOD_REQUEST_CREATED`, `BLOOD_DONATION_OFFERED`, `BLOOD_REQUEST_UPDATED`, `BLOOD_DONATION_CONFIRMED`, `MEDICINE_ORDER_CREATED`, `MEDICINE_ORDER_UPDATED`, `MEDICINE_DONATION_OFFERED`, `MEDICINE_DONATION_REVIEWED`, `MEDICINE_ASSISTANCE_UPDATED`, `LAB_APPOINTMENT_CREATED`, `LAB_APPOINTMENT_UPDATED`, `LAB_RESULT_AVAILABLE`, `PROVIDER_APPOINTMENT_CREATED`, `PROVIDER_APPOINTMENT_UPDATED`) | Deduplication, inbox filtering, click-to-open navigation, unread badge performance |
| **`incidents`** | `assigned_hospital_id UUID REFERENCES hospitals(id) ON DELETE SET NULL`, `assigned_ambulance_id UUID REFERENCES ambulances(id) ON DELETE SET NULL`, `assigned_doctor_id UUID REFERENCES users(id) ON DELETE SET NULL`, `eta_to_scene_minutes INTEGER`, `eta_to_hospital_minutes INTEGER`<br>Index: `idx_incidents_assigned_hospital ON incidents(assigned_hospital_id, status)` | Binds selected hospital, ambulance, and doctor to incident lifecycle |
| **`hospital_partner_requests`** | `hospital_id UUID REFERENCES hospitals(id) ON DELETE SET NULL`, `reviewed_by UUID REFERENCES users(id) ON DELETE SET NULL`, `reviewed_at TIMESTAMPTZ`, `review_notes VARCHAR(500)`, `latitude DOUBLE PRECISION`, `longitude DOUBLE PRECISION` | Links verified `HOSPITAL` user accounts to their own hospital facility upon Admin approval |
| **`hospitals`** | `er_beds_available INTEGER CHECK (er_beds_available IS NULL OR er_beds_available >= 0)`, `icu_beds_available INTEGER CHECK (icu_beds_available IS NULL OR icu_beds_available >= 0)`, `total_er_beds INTEGER`, `total_icu_beds INTEGER` | Granular Hospital ER/ICU capacity management |
| **`medicines`** | `strength VARCHAR(64)`, `category VARCHAR(64)`, `manufacturer VARCHAR(120)` | Searchable dosage strength & category metadata |
| **`medicine_orders`** | `prescription_reference VARCHAR(500)`, `prescription_verified BOOLEAN NOT NULL DEFAULT FALSE`, `prescription_verified_by UUID REFERENCES users(id) ON DELETE SET NULL`, `prescription_verified_at TIMESTAMPTZ`, `rejection_reason VARCHAR(500)`, `total_price NUMERIC(10,2)`<br>CHECK constraint on `order_status` (`PLACED`, `CONFIRMED`, `RX_PENDING`, `APPROVED`, `DISPENSED`, `DISPATCHED`, `COMPLETED`, `REJECTED`, `CANCELLED`) *(preserves all live DB rows including `DISPENSED` and E2E `CONFIRMED`)* | Safe pharmacist Rx verification + status state guard |
| **`lab_services`** | `preparation_instructions VARCHAR(1000)`, `available BOOLEAN NOT NULL DEFAULT TRUE`, `home_collection_supported BOOLEAN NOT NULL DEFAULT FALSE`, `sample_type VARCHAR(64)` | Prep instructions, home-collection capability, service availability |
| **`lab_appointments`** | `home_collection BOOLEAN NOT NULL DEFAULT FALSE`, `collection_address VARCHAR(255)`, `result_file_url VARCHAR(500)`, `result_metrics JSONB`, `clinician_disclaimer VARCHAR(500)`, `verified_by UUID REFERENCES users(id) ON DELETE SET NULL`, `completed_at TIMESTAMPTZ`<br>CHECK constraint on `status` (`BOOKED`, `CONFIRMED`, `SAMPLE_COLLECTED`, `IN_PROGRESS`, `COMPLETED`, `CANCELLED`) | Home sample collection + structured/file results + non-diagnostic clinician disclaimer |
| **`medical_providers`** | `owner_user_id UUID REFERENCES users(id) ON DELETE SET NULL`, `on_duty BOOLEAN NOT NULL DEFAULT TRUE`, `consultation_fee NUMERIC(10,2)`, `bio VARCHAR(1000)` | Doctor portal self-scoping and on-duty availability toggle |
| **`medical_handovers`** | `acknowledged_by UUID REFERENCES users(id) ON DELETE SET NULL`, `assigned_doctor_id UUID REFERENCES users(id) ON DELETE SET NULL`, `handover_notes VARCHAR(1000)` | Explicit clinician acknowledgement audit & doctor assignment |
| **`pharmacies`, `blood_banks`, `laboratories`** | `owner_user_id UUID REFERENCES users(id) ON DELETE SET NULL`, `verification_status VARCHAR(24) NOT NULL DEFAULT 'VERIFIED' CHECK (verification_status IN ('PENDING','VERIFIED','DECLINED'))`, `verified_by UUID REFERENCES users(id) ON DELETE SET NULL`, `verified_at TIMESTAMPTZ` | Organization-instance ownership isolation & Admin verification queue |
| **`blood_requests`** | `inventory_deducted BOOLEAN NOT NULL DEFAULT FALSE`, `reviewed_by UUID REFERENCES users(id) ON DELETE SET NULL`, `reviewed_at TIMESTAMPTZ`, `rejection_reason VARCHAR(500)`<br>CHECK constraint on `status` (`PENDING`, `APPROVED`, `ALLOCATED`, `PARTIAL`, `DISPATCHED`, `FULFILLED`, `REJECTED`, `CANCELLED`) *(preserves all live DB rows including `ALLOCATED` and `DISPATCHED`; `urgency` preserves `STANDARD`, `ROUTINE`, `URGENT`, `STAT`, `CRITICAL`)* | Auditable blood request triage lifecycle & single-deduction stock guard |

---

## 4. Entity-Relationship Diagram (Mermaid `erDiagram`)

```mermaid
erDiagram
    users ||--o{ user_roles : has
    roles ||--o{ user_roles : assigned_to
    users ||--o{ refresh_tokens : owns
    users ||--o| medical_profiles : has
    users ||--o{ emergency_contacts : defines
    users ||--o| volunteer_profiles : onboards
    users ||--o| hospital_partner_requests : submits
    users ||--o{ disaster_mode_state : activates
    users ||--o{ notifications : receives
    users ||--o{ user_push_tokens : registers
    users ||--o| user_notification_preferences : configures
    users ||--o{ audit_logs : performs
    training_courses ||--o{ training_lessons : contains
    training_courses ||--o{ training_results : records
    users ||--o{ training_results : completes

    emergency_types ||--o{ incidents : categorizes
    users ||--o{ incidents : reports
    users ||--o{ incidents : assigned_doctor
    hospitals ||--o{ incidents : assigned_hospital
    ambulances ||--o{ incidents : assigned_ambulance
    incidents ||--o{ incident_status_history : logs
    incidents ||--o| triage_assessments : triaged_by
    incidents ||--o{ incident_idempotency_keys : deduplicated_by
    incidents ||--o{ emergency_responses : dispatches
    volunteer_profiles ||--o{ emergency_responses : responds_to
    ambulances ||--o{ emergency_responses : unit_assigned
    ambulances ||--o{ ambulance_tracking : breadcrumbs

    hospitals ||--o{ hospital_specialties : offers
    hospitals ||--o{ hospital_resources : equips
    hospitals ||--o{ hospital_partner_requests : links
    incidents ||--o{ medical_handovers : hands_over
    hospitals ||--o{ medical_handovers : receives

    notification_events ||--o{ notification_deliveries : fans_out
    notifications ||--o{ notification_deliveries : tracks_delivery
    users ||--o{ notification_deliveries : targeted_user

    users ||--o| blood_donor_profiles : registers_donor
    users ||--o{ blood_banks : owns
    blood_banks ||--o{ blood_inventory : holds
    blood_banks ||--o{ blood_requests : receives
    users ||--o{ blood_requests : requests
    blood_banks ||--o{ blood_donation_offers : schedules
    blood_requests ||--o{ blood_donation_offers : matches
    users ||--o{ blood_donation_offers : offers

    users ||--o{ pharmacies : owns
    pharmacies ||--o{ pharmacy_inventory : stocks
    medicines ||--o{ pharmacy_inventory : stocked_at
    pharmacies ||--o{ medicine_orders : fulfills
    medicines ||--o{ medicine_orders : ordered
    users ||--o{ medicine_orders : places
    medicine_orders ||--o{ medical_deliveries : ships_via
    pharmacies ||--o{ medicine_donations : inspects
    users ||--o{ medicine_donations : donates
    pharmacies ||--o{ medicine_assistance_requests : reviews
    medicine_donations ||--o{ medicine_assistance_requests : allocates_to

    users ||--o{ laboratories : owns
    laboratories ||--o{ lab_services : provides
    laboratories ||--o{ lab_appointments : hosts
    lab_services ||--o{ lab_appointments : booked_for
    users ||--o{ lab_appointments : books

    users ||--o{ medical_providers : owns
    medical_providers ||--o{ provider_appointments : hosts
    users ||--o{ provider_appointments : schedules
```

---

## 5. Spatial PostGIS & Concurrency Integrity Rules

1. **Spatial Triggers (`SRID 4326`):** `smartaid_set_geography()` automatically populates `location GEOGRAPHY(POINT, 4326)` on `INSERT` / `UPDATE OF latitude, longitude` across all spatial tables (`incidents`, `volunteer_profiles`, `hospitals`, `ambulances`, `ambulance_tracking`, `aed_devices`, `pharmacies`, `blood_banks`, `laboratories`, `medical_providers`, and in V10 `blood_donor_profiles`), backed by `GiST` indexes.
2. **Deadlock-Free Locking Order:** Any transaction locking multiple dispatch records **must** acquire `SELECT ... FOR UPDATE` in deterministic order:
   1. `incidents` row (`findByIdForUpdate`)
   2. `volunteer_profiles` rows sorted ascending by `user_id` UUID (`findByIdForUpdate`)
   3. `blood_inventory` / `pharmacy_inventory` rows sorted by `id` UUID when decrementing/crediting stock.
3. **Advisory Idempotency Locks:** `incident_idempotency_keys` uses `pg_advisory_xact_lock(hashtext(reporterId || ':' || requestKey))` to serialize duplicate SOS retries.
4. **Notification Idempotency:** `notification_events.event_key` (`UNIQUE`) and `uq_notifications_user_event_key` prevent duplicate user-visible rows even under outbox relay retries.
5. **Demo Ownership Backfill Policy (Phase 7):** `owner_user_id` on `pharmacies`, `blood_banks`, `laboratories`, and `medical_providers` (plus `hospital_partner_requests.hospital_id`) remains nullable in V10 so pre-existing rows migrate cleanly. In Phase 7, `SmartAidDemoSeeder` links the 5 seeded demo organization accounts (`demo.hospital`, `demo.pharmacist`, `demo.bloodbank`, `demo.lab`, `demo.doctor`) to their corresponding `DEMO • ...` facilities when `smartaid.demo.seed=true`, ensuring demo sessions satisfy strict tenant ownership checks immediately.
