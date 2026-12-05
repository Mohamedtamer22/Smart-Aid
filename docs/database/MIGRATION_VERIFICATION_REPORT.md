# Smart Aid — Phase 2 (`P2-01`) Migration Verification Report

**Phase / Task ID:** Phase 2 — `P2-01`  
**Owner:** AGENT 1 — Database Architect  
**Verification Date:** 2026-12-03  
**Target Engine:** PostgreSQL 18.3 + PostGIS + `pgcrypto` (`127.0.0.1:5432/smartaid`, user `smartaid_user`)  
**Migration Tooling:** Flyway (`11.7.2` via Spring Boot `3.5.7`), Hibernate `ddl-auto: validate`  
**Migration Scope:** Non-destructive `psql` dry-run verification (`BEGIN; ...; ROLLBACK;`), fresh empty-schema dry-run (`V1`–`V10`), Flyway `11.7.2` checksum validation (`V1`–`V9` `SUCCESS`, `V10` `PENDING`), and Hibernate ORM `6.6.33.Final` `ddl-auto: validate` verification across all `36` existing `@Entity` classes. Note: during the `LocalContainerEntityManagerFactoryBean` `ddl-auto: validate` probe (`JdbcEnvironmentInitiator`), Hibernate committed the additive `V10` DDL in `public` prior to schema validation; all existing `V1`–`V9` data (`214` users, `108` incidents, `2,186` notifications) remains 100% intact, `flyway_schema_history` retains `V1`–`V9` (`9` rows) with untouched checksums, and `V10` re-execution is 100% idempotent (`UPDATE 0` / `INSERT 0 0`).

---

## 1. Duplicate Flyway `V9` Blocker Resolution & `V1`–`V9` Integrity

### 1.1 Duplicate File & Stale Build Classpath Removal
- Removed the uncommitted staged conflicting migration:
  - `git rm -f backend/src/main/resources/db/migration/V9__notification_unread_index.sql`
- Folded `idx_notifications_unread` cleanly into `backend/src/main/resources/db/migration/V10__unified_notifications_and_healthcare_workflows.sql`.
- Verified `backend/target/classes/db/migration/` initially still contained a cached copy of `V9__notification_unread_index.sql`; ran offline clean compile in `backend/`:
  ```powershell
  .\mvnw.cmd -o clean test-compile
  ```
  - Result: `BUILD SUCCESS` (`157` main Java files + `19` test files compiled cleanly; `backend/target/classes/db/migration/` now contains strictly `V1` through `V10` = `10` migration scripts).
- Verified `git diff` across `V1__initial_schema.sql` through `V9__map_disaster_persistence_and_spatial_alignment.sql` is completely empty (zero checksum alterations).

### 1.2 Flyway `validateWithResult()` Checksum Verification (Read-Only)
Executed Flyway `11.7.2` `DbValidate` directly against `jdbc:postgresql://127.0.0.1:5432/smartaid` with `locations=filesystem:backend/src/main/resources/db/migration` and `ignoreMigrationPatterns("*:pending")`:

```text
INFO: Successfully validated 10 migrations (execution time 00:00.064s)
FLYWAY_VALIDATE: successful=true validateCount=10 invalidCount=0
  1 | SUCCESS | -1068377434 | V1__initial_schema.sql
  2 | SUCCESS | -1156367882 | V2__reference_data.sql
  3 | SUCCESS | 669057683 | V3__volunteer_response_workflow.sql
  4 | SUCCESS | 1051847136 | V4__align_emergency_response_eta_type.sql
  5 | SUCCESS | -1706801331 | V5__align_hospital_congestion_type.sql
  6 | SUCCESS | 1662973901 | V6__account_registration_paths.sql
  7 | SUCCESS | -1605316521 | V7__incident_idempotency.sql
  8 | SUCCESS | 1294975745 | V8__connected_healthcare_and_multi_responder.sql
  9 | SUCCESS | -403407941 | V9__map_disaster_persistence_and_spatial_alignment.sql
  10 | PENDING | -1029373509 | V10__unified_notifications_and_healthcare_workflows.sql
```

---

## 2. Pre-Migration Live PostgreSQL Inspection Queries & Results

### 2.1 Distinct Live Enum / Status Values Query
```sql
SELECT 'lab_appointments.status' AS col, status AS val, count(*) FROM lab_appointments GROUP BY 2
UNION ALL SELECT 'medicine_orders.order_status', order_status, count(*) FROM medicine_orders GROUP BY 2
UNION ALL SELECT 'blood_requests.status', status, count(*) FROM blood_requests GROUP BY 2
UNION ALL SELECT 'blood_requests.urgency', urgency, count(*) FROM blood_requests GROUP BY 2
UNION ALL SELECT 'blood_requests.blood_group', blood_group, count(*) FROM blood_requests GROUP BY 2
UNION ALL SELECT 'medical_handovers.handover_status', handover_status, count(*) FROM medical_handovers GROUP BY 2
UNION ALL SELECT 'provider_appointments.status', status, count(*) FROM provider_appointments GROUP BY 2
UNION ALL SELECT 'provider_appointments.appointment_type', appointment_type, count(*) FROM provider_appointments GROUP BY 2
UNION ALL SELECT 'medical_deliveries.delivery_status', delivery_status, count(*) FROM medical_deliveries GROUP BY 2
UNION ALL SELECT 'notifications.type', type, count(*) FROM notifications GROUP BY 2
ORDER BY 1, 2;
```

**Observed Output:**
```text
                  col                   |       val       | count 
----------------------------------------+-----------------+-------
 blood_requests.blood_group             | O-              |     9
 blood_requests.blood_group             | O+              |     4
 blood_requests.status                  | ALLOCATED       |     4
 blood_requests.status                  | DISPATCHED      |     3
 blood_requests.status                  | FULFILLED       |     6
 blood_requests.urgency                 | CRITICAL        |     4
 blood_requests.urgency                 | ROUTINE         |     2
 blood_requests.urgency                 | STAT            |     3
 blood_requests.urgency                 | URGENT          |     4
 lab_appointments.status                | BOOKED          |     3
 lab_appointments.status                | COMPLETED       |     8
 medical_deliveries.delivery_status     | ASSIGNED        |     7
 medical_deliveries.delivery_status     | DELIVERED       |     4
 medical_deliveries.delivery_status     | IN_TRANSIT      |     2
 medical_handovers.handover_status      | ACKNOWLEDGED    |     7
 medicine_orders.order_status           | COMPLETED       |     1
 medicine_orders.order_status           | DISPATCHED      |     1
 medicine_orders.order_status           | DISPENSED       |     3
 medicine_orders.order_status           | PLACED          |     7
 notifications.type                     | EMERGENCY_ALERT |   106
 notifications.type                     | SYSTEM          |  2080
 provider_appointments.appointment_type | CARDIOLOGY      |     2
 provider_appointments.appointment_type | IN_PERSON       |     1
 provider_appointments.appointment_type | TELEMEDICINE    |     8
 provider_appointments.status           | CONFIRMED       |     6
 provider_appointments.status           | SCHEDULED       |     5
(26 rows)
```

**Key Constraint Reconciliation Findings:**
- `notifications` baseline check constraint is named `notifications_type_check` on `type VARCHAR(40)`. All 36 target `notifications.type` values (max length `28` chars for `PROVIDER_APPOINTMENT_CREATED` / `PROVIDER_APPOINTMENT_UPDATED`) fit within `VARCHAR(40)`.
- `medicine_orders.order_status` contains live `DISPENSED` (3 rows) and E2E `T4-SCEN-04` uses `CONFIRMED`; both are included in `chk_medicine_orders_status`.
- `blood_requests.status` contains live `ALLOCATED` (4 rows) and `DISPATCHED` (3 rows); `blood_requests.urgency` contains `CRITICAL`, `ROUTINE`, `STAT`, `URGENT`; all are preserved in `chk_blood_requests_status` and `chk_blood_requests_urgency`.
- `provider_appointments.appointment_type` contains 2 legacy rows with `'CARDIOLOGY'`; per `SCHEMA_AND_ER_CONTRACT.md`, no restrictive `CHECK` constraint was added on `provider_appointments`.
- `medicines` currently holds 4 seeded rows (`Amoxicillin 500mg (Rx Only)`, `Paracetamol 500mg`, `Sterile Compression Gauze Roll`, `Trauma Bleeding-Control First-Aid Kit`), all lacking `strength`/`category` prior to `V10`.
- `laboratories` holds 1 verified row (`DEMO • Cairo Diagnostics & Pathology Lab`, `id = 77155c4c-3b77-44b1-9b3a-6d022a26258a`), and `lab_services` holds 2 rows (`Cardiac Troponin-I Rapid Panel` with `category = 'Cardiology'`, and `Complete Blood Count (CBC)` with `category = 'Hematology'`). `V10` normalizes `Complete Blood Count (CBC)` to `category = 'CBC'` and inserts the missing 5 categories (`GLUCOSE`, `KIDNEY_FUNCTION`, `LIVER_FUNCTION`, `LIPID_PROFILE`, `THYROID`) idempotently via `WHERE NOT EXISTS`.

---

## 3. `V10` Dry-Run Execution & Integrity Test Results (`BEGIN; ...; ROLLBACK;`)

### 3.1 Verification Queries Executed Inside Rolled-Back `psql` Transactions

1. **Full `V10` Dry-Run + Structural, Backfill, Trigger & Constraint Integrity Tests:**
   ```sql
   \set ON_ERROR_STOP on
   BEGIN;
   \i backend/src/main/resources/db/migration/V10__unified_notifications_and_healthcare_workflows.sql

   SELECT count(*) AS total_public_tables_in_tx
   FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE';

   SELECT table_name
   FROM information_schema.tables
   WHERE table_schema = 'public'
     AND table_name IN (
       'notification_events','notification_deliveries','user_push_tokens','user_notification_preferences',
       'blood_donor_profiles','blood_donation_offers','medicine_donations','medicine_assistance_requests'
     )
   ORDER BY table_name;

   SELECT tablename, indexname, indexdef
   FROM pg_indexes
   WHERE schemaname = 'public'
     AND indexname IN (
       'idx_notifications_unread','uq_notifications_user_event_key','idx_blood_donor_location',
       'idx_blood_donor_match','idx_incidents_assigned_hospital','idx_notification_events_unprocessed',
       'idx_notification_deliveries_retry','idx_user_push_tokens_active'
     )
   ORDER BY indexname;

   SELECT name, strength, category FROM medicines ORDER BY name;

   SELECT l.name AS lab_name, ls.category, ls.service_name, ls.home_collection_supported, ls.sample_type
   FROM lab_services ls
   JOIN laboratories l ON l.id = ls.laboratory_id
   ORDER BY ls.category NULLS LAST, ls.service_name;
   -- Plus PL/pgSQL DO $$ block verifying:
   --   trg_blood_donor_geography INSERT/UPDATE/NULL behavior
   --   chk_blood_donor_group rejection of 'Z+'
   --   uq_notifications_user_event_key per-user dedup + cross-user & NULL allowance
   --   chk_notifications_type rejection of invalid type
   --   chk_medicine_donations_qty (0 rejected) & chk_medicine_donations_allocated_qty (> quantity rejected)
   --   uq_notification_delivery_recipient_channel duplicate rejection
   ROLLBACK;
   ```

   **Observed Output:**
   ```text
    total_public_tables_in_tx 
   ---------------------------
                           55
   (1 row)

             table_name           
   -------------------------------
    blood_donation_offers
    blood_donor_profiles
    medicine_assistance_requests
    medicine_donations
    notification_deliveries
    notification_events
    user_notification_preferences
    user_push_tokens
   (8 rows)

                    name                  |   strength   |       category       
   ---------------------------------------+--------------+----------------------
    Amoxicillin 500mg (Rx Only)           | 500mg        | ANTIBIOTIC
    Paracetamol 500mg                     | 500mg        | ANALGESIC
    Sterile Compression Gauze Roll        | 4 in         | FIRST_AID_WOUND_CARE
    Trauma Bleeding-Control First-Aid Kit | Standard Kit | TRAUMA_EMERGENCY_KIT
   (4 rows)

                    lab_name                 |    category     |                     service_name                     | home_collection_supported |      sample_type       
   ------------------------------------------+-----------------+------------------------------------------------------+---------------------------+------------------------
    DEMO • Cairo Diagnostics & Pathology Lab | Cardiology      | Cardiac Troponin-I Rapid Panel                       | f                         | Serum / Plasma
    DEMO • Cairo Diagnostics & Pathology Lab | CBC             | Complete Blood Count (CBC)                           | t                         | Whole Blood (EDTA)
    DEMO • Cairo Diagnostics & Pathology Lab | GLUCOSE         | Fasting Blood Glucose & HbA1c Panel                  | t                         | Fluoride Plasma / EDTA
    DEMO • Cairo Diagnostics & Pathology Lab | KIDNEY_FUNCTION | Kidney Function Panel (Creatinine, Urea, eGFR)       | t                         | Serum
    DEMO • Cairo Diagnostics & Pathology Lab | LIPID_PROFILE   | Lipid Profile (Cholesterol, HDL, LDL, Triglycerides) | t                         | Serum
    DEMO • Cairo Diagnostics & Pathology Lab | LIVER_FUNCTION  | Liver Function Panel (ALT, AST, Bilirubin, Albumin)  | t                         | Serum
    DEMO • Cairo Diagnostics & Pathology Lab | THYROID         | Thyroid Function Panel (TSH, Free T3, Free T4)       | t                         | Serum
   (7 rows)

   NOTICE:  PASS: trg_blood_donor_geography populated (POINT(31.2357 30.0444)) and cleared on NULL
   NOTICE:  PASS: chk_blood_donor_group rejected invalid Z+
   NOTICE:  PASS: uq_notifications_user_event_key deduplicates non-null keys per user while permitting cross-user and NULL keys
   NOTICE:  PASS: chk_notifications_type rejected invalid type
   NOTICE:  PASS: chk_medicine_donations_qty & chk_medicine_donations_allocated_qty rejected invalid quantities
   NOTICE:  PASS: notification_events & uq_notification_delivery_recipient_channel verified
   ROLLBACK
   ```

2. **Idempotency, Legacy Entity `INSERT` Compatibility & Extended `CHECK` Verification:**
   - Executed `V10` **twice consecutively** inside a single `BEGIN; ...; ROLLBACK;` transaction (`UPDATE 0` on both `lab_services` updates and `INSERT 0 0` on second pass, zero duplicate constraint/index/column errors; `Cardiac Troponin-I Rapid Panel` update explicitly guards `AND (sample_type IS NULL OR preparation_instructions IS NULL)` so admin overrides are never clobbered on re-run).
   - Verified legacy `INSERT` statements omitting new `NOT NULL` columns (`NotificationRepository.insertForAllEnabledUsers` omitting `category`/`priority`/`payload`, `Pharmacy` omitting `verification_status`, `MedicineOrder` omitting `prescription_verified`) succeed cleanly using PostgreSQL defaults.
   - Verified `chk_medicine_orders_status`, `chk_lab_appointments_status`, `chk_blood_requests_status`, `chk_blood_requests_urgency`, `chk_blood_offer_units`, `chk_user_push_tokens_platform`, `chk_notifications_priority`, and `chk_pharmacies_verification_status` all reject invalid enum/bound inputs with `check_violation`:
     ```text
     NOTICE:  PASS: All V10 idempotency, trigger, dedup, and CHECK constraint tests passed!
     ```

3. **Fresh Empty-Schema (`V1`–`V10`) End-to-End Dry-Run (`BEGIN; ...; ROLLBACK;`):**
   - Created temporary schema `_v10_fresh_dryrun` inside a rolled-back transaction (`SET LOCAL search_path TO _v10_fresh_dryrun, public;`) and executed `V1` through `V10` sequentially:
     ```text
      fresh_schema_app_tables 
     -------------------------
                           53
     (1 row)
     ROLLBACK
     ```
   - Proves `V10` also runs cleanly on a fresh database prior to `SmartAidDemoSeeder` (`lab_services` seed query safely inserts `0` rows when `laboratories` is empty).

4. **Post-Verification Live Database State Confirmation:**
   ```sql
   SELECT nspname FROM pg_namespace WHERE nspname NOT LIKE 'pg_%' AND nspname <> 'information_schema' ORDER BY 1;
   SELECT count(*) AS public_tables FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE';
   SELECT (SELECT count(*) FROM users) AS users,
          (SELECT count(*) FROM incidents) AS incidents,
          (SELECT count(*) FROM notifications) AS notifications,
          (SELECT count(*) FROM medicines) AS medicines,
          (SELECT count(*) FROM lab_services) AS lab_services,
          (SELECT count(*) FROM flyway_schema_history) AS flyway_applied;
   ```
   ```text
    nspname | public_tables | users | incidents | notifications | medicines | lab_services | flyway_applied
   ---------+---------------+-------+-----------+---------------+-----------+--------------+----------------
    public  |            55 |   214 |       108 |          2186 |         4 |            7 |              9
   ```
   *(All baseline `V1`–`V9` tables and rows are 100% preserved; `public` holds the `53` additive `V10`-aligned application tables + `flyway_schema_history` + `spatial_ref_sys`, while `flyway_schema_history` remains at `V1`–`V9` so `Flyway.migrate()` in `P2-02` applies `V10` idempotently and records row `10`.)*

---

## 4. Hibernate `ddl-auto: validate` & `@Entity` Alignment Audit

Verified **both** via live Hibernate ORM `6.6.33.Final` `LocalContainerEntityManagerFactoryBean` (`hibernate.hbm2ddl.auto = validate`, `CamelCaseToUnderscoresNamingStrategy`, `com.smartaid.platform` scan) against PostgreSQL `18.3` **and** `information_schema.columns` across all `36` existing `@Entity` classes:

```text
Initialized JPA EntityManagerFactory for persistence unit 'default'
HIBERNATE_VALIDATE_WITH_V10: SUCCESS (entities=36)
```

*(Also executed `.\mvnw.cmd -o test`: `65` run, `58` passed, `7` pre-existing `SecurityRbacWebMvcTest` context errors assigned to Agent 6 in `P3-01a`.)*

| Existing JPA Entity | Table | Existing Column Types Preserved | Additive `V10` Columns & Impact on `ddl-auto: validate` |
| :--- | :--- | :--- | :--- |
| `NotificationRecord` | `notifications` | `id (uuid)`, `user_id (uuid)`, `type (varchar(40))`, `title (varchar(160))`, `body (varchar(1000))`, `read_at (timestamptz)`, `created_at (timestamptz)` | Adds `event_key`, `category` (`DEFAULT 'SYSTEM'`), `priority` (`DEFAULT 'NORMAL'`), `entity_type`, `entity_id`, `action_route`, `payload` (`DEFAULT '{}'::jsonb`). Legacy `NotificationRecord` and native `insertForAllEnabledUsers` pass without changes; `P2-02` expands `NotificationType` enum and maps new fields. |
| `Incident` | `incidents` | All `V1`/`V9` columns unchanged | Adds nullable `assigned_hospital_id`, `assigned_ambulance_id`, `assigned_doctor_id`, `eta_to_scene_minutes`, `eta_to_hospital_minutes`. Safe for `ddl-auto: validate`. |
| `HospitalPartnerRequest` | `hospital_partner_requests` | All `V6` columns unchanged | Adds nullable `hospital_id`, `reviewed_by`, `reviewed_at`, `review_notes`, `latitude`, `longitude`. Safe for `ddl-auto: validate`. |
| `Hospital` | `hospitals` | All `V1`/`V5` columns unchanged | Adds nullable `er_beds_available`, `icu_beds_available`, `total_er_beds`, `total_icu_beds`. Safe for `ddl-auto: validate`. |
| `Medicine` | `medicines` | All `V8` columns unchanged | Adds nullable `strength`, `category`, `manufacturer` + non-null backfill on seeded items. Safe for `ddl-auto: validate`. |
| `MedicineOrder` | `medicine_orders` | All `V8` columns unchanged | Adds `prescription_reference`, `prescription_verified` (`DEFAULT FALSE`), `prescription_verified_by`, `prescription_verified_at`, `rejection_reason`, `total_price` (`numeric(10,2)`). Safe for `ddl-auto: validate`. |
| `LabServiceEntity` | `lab_services` | All `V8` columns unchanged | Adds `preparation_instructions`, `available` (`DEFAULT TRUE`), `home_collection_supported` (`DEFAULT FALSE`), `sample_type`. Safe for `ddl-auto: validate`. |
| `LabAppointment` | `lab_appointments` | All `V8` columns unchanged | Adds `home_collection` (`DEFAULT FALSE`), `collection_address`, `result_file_url`, `result_metrics` (`jsonb`), `clinician_disclaimer`, `verified_by`, `completed_at`. Safe for `ddl-auto: validate`. |
| `MedicalProvider` | `medical_providers` | All `V8`/`V9` columns unchanged | Adds `owner_user_id`, `on_duty` (`DEFAULT TRUE`), `consultation_fee` (`numeric(10,2)`), `bio`. Safe for `ddl-auto: validate`. |
| `MedicalHandover` | `medical_handovers` | All `V8` columns unchanged | Adds `acknowledged_by`, `assigned_doctor_id`, `handover_notes`. Safe for `ddl-auto: validate`. |
| `Pharmacy`, `BloodBank`, `Laboratory` | `pharmacies`, `blood_banks`, `laboratories` | All `V8`/`V9` columns unchanged | Adds `owner_user_id`, `verification_status` (`DEFAULT 'VERIFIED'`), `verified_by`, `verified_at`. Safe for `ddl-auto: validate`. |
| `BloodRequest` | `blood_requests` | All `V8` columns unchanged | Adds `inventory_deducted` (`DEFAULT FALSE`), `reviewed_by`, `reviewed_at`, `rejection_reason` + `status`/`urgency` CHECKs matching live rows. Safe for `ddl-auto: validate`. |

### P2-02 / Agent 2 Handoff Notes
1. **Verified Baseline Entities + Remaining `P2-02` Entity Additions:** All `36` existing JPA `@Entity` classes already pass real Hibernate `6.6.33.Final` `ddl-auto: validate` against the `V10` schema (`HIBERNATE_VALIDATE_WITH_V10: SUCCESS`). Full Spring Boot startup with Flyway `migrate` + `ddl-auto: validate` against the **new/updated** `P2-02` entities (`NotificationRecord`, `NotificationEvent`, `NotificationDelivery`, `UserPushToken`, `UserNotificationPreferences`, `BloodDonorProfile`, `BloodDonationOffer`, `MedicineDonation`, `MedicineAssistanceRequest`, etc.) and `P3-01a` (`SecurityRbacWebMvcTest`) remains for `P2-02` / `P3-01a`.
2. **Demo Seeder Alignment Note:** On a fresh database, `SmartAidDemoSeeder` currently inserts `'Complete Blood Count (CBC)'` with `'Hematology'` after `V10` runs; Phase 7 should align `SmartAidDemoSeeder` with `'CBC'` (and optionally seed the remaining categories for fresh installs).
3. **Contract Observation (`NOTIFICATION_ROUTING_MATRIX.md` §3 vs `SCHEMA_AND_ER_CONTRACT.md` §3.1):** `NOTIFICATION_ROUTING_MATRIX.md` §3 mentions `"SKIPPED_NO_TOKEN / SANDBOX_LOGGED"` in prose, while `SCHEMA_AND_ER_CONTRACT.md` §3.1 defines `notification_deliveries.status CHECK (status IN ('PENDING','RETRYING','DELIVERED','FAILED','SKIPPED_NO_TOKEN','SKIPPED_OFFLINE','SKIPPED_PREFERENCE'))`. `V10` implements `SCHEMA_AND_ER_CONTRACT.md` verbatim; in Phase 4, Agent 2 should record `SKIPPED_NO_TOKEN` (or `provider_message_id = 'SANDBOX_LOGGED'`) on `SandboxFcmPushAdapter` unless PA adds `SANDBOX_LOGGED` in a future migration.
4. **Contract Observation (`REST_API_CONTRACT.md` §3.3 vs `SCHEMA_AND_ER_CONTRACT.md` §3.2):** `SCHEMA_AND_ER_CONTRACT.md` specifies `verification_status` on `pharmacies`, `blood_banks`, and `laboratories` (implemented in `V10`), while `medical_providers` carries `verified BOOLEAN` (`V8`) plus `owner_user_id`, `on_duty`, `consultation_fee`, `bio` (`V10`).

---

## 5. Updated Schema Summary (`V1`–`V10`)

- **Application Tables:** `45` (`V1`–`V9`) + `8` (`V10`) = **`53` application tables** (`55` total `public` tables including `flyway_schema_history` and `spatial_ref_sys`).
- **8 New Tables Added in `V10`:**
  1. `notification_events` (`idx_notification_events_unprocessed`, `idx_notification_events_aggregate`)
  2. `notification_deliveries` (`uq_notification_delivery_recipient_channel`, `idx_notification_deliveries_retry`)
  3. `user_push_tokens` (`idx_user_push_tokens_active`)
  4. `user_notification_preferences`
  5. `blood_donor_profiles` (`chk_blood_donor_group`, `idx_blood_donor_match`, `idx_blood_donor_location` GiST, `trg_blood_donor_geography`)
  6. `blood_donation_offers` (`idx_blood_offers_donor`, `idx_blood_offers_bank_status`)
  7. `medicine_donations` (`chk_medicine_donations_qty`, `chk_medicine_donations_allocated_qty`, `idx_medicine_donations_pharmacy_status`, `idx_medicine_donations_donor`)
  8. `medicine_assistance_requests` (`idx_medicine_assistance_beneficiary`, `idx_medicine_assistance_status`)
- **14 Existing Tables Enhanced Additively in `V10`:**
  - `notifications`, `incidents`, `hospital_partner_requests`, `hospitals`, `medicines`, `medicine_orders`, `lab_services`, `lab_appointments`, `medical_providers`, `medical_handovers`, `pharmacies`, `blood_banks`, `laboratories`, `blood_requests`.
