-- ============================================================================
-- Smart Aid V10: Unified Notifications, Outbox/Delivery/Push/Preferences,
-- Incident Responder/Hospital/Doctor Binding, Blood Donor & Donation Offers,
-- Safe Pharmacy Rx/Donations/Assistance, Lab Catalog/Results & Org Ownership
-- ============================================================================
-- Forward-only, strictly additive migration aligned with:
--   docs/database/SCHEMA_AND_ER_CONTRACT.md
--   docs/notification-matrix/NOTIFICATION_ROUTING_MATRIX.md
-- Preserves all V1-V9 objects and all existing live PostgreSQL rows.

-- ----------------------------------------------------------------------------
-- 1. Notifications Enhancements & Folded Unread Index (from duplicate V9)
-- ----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_notifications_unread
  ON notifications (user_id, created_at DESC)
  WHERE read_at IS NULL;

ALTER TABLE notifications ADD COLUMN IF NOT EXISTS event_key VARCHAR(160);
ALTER TABLE notifications ADD COLUMN IF NOT EXISTS category VARCHAR(32) NOT NULL DEFAULT 'SYSTEM';
ALTER TABLE notifications ADD COLUMN IF NOT EXISTS priority VARCHAR(16) NOT NULL DEFAULT 'NORMAL';
ALTER TABLE notifications ADD COLUMN IF NOT EXISTS entity_type VARCHAR(64);
ALTER TABLE notifications ADD COLUMN IF NOT EXISTS entity_id UUID;
ALTER TABLE notifications ADD COLUMN IF NOT EXISTS action_route VARCHAR(255);
ALTER TABLE notifications ADD COLUMN IF NOT EXISTS payload JSONB NOT NULL DEFAULT '{}'::jsonb;

CREATE UNIQUE INDEX IF NOT EXISTS uq_notifications_user_event_key
  ON notifications (user_id, event_key)
  WHERE event_key IS NOT NULL;

DO $$
BEGIN
  ALTER TABLE notifications DROP CONSTRAINT IF EXISTS notifications_type_check;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_notifications_type' AND conrelid = 'notifications'::regclass
  ) THEN
    ALTER TABLE notifications
      ADD CONSTRAINT chk_notifications_type CHECK (
        type IN (
          'EMERGENCY_ALERT',
          'RESPONDER_ASSIGNED',
          'INCIDENT_ACCEPTED',
          'AMBULANCE_ASSIGNED',
          'HOSPITAL_RECOMMENDED',
          'STATUS_CHANGED',
          'SYSTEM',
          'SOS_CREATED',
          'SOS_UPDATED',
          'SOS_CANCELLED',
          'VOLUNTEER_MATCHED',
          'VOLUNTEER_ACCEPTED',
          'VOLUNTEER_ARRIVED',
          'VOLUNTEER_COMPLETED',
          'EMS_ASSIGNED',
          'HOSPITAL_ASSIGNED',
          'DOCTOR_ASSIGNED',
          'INCIDENT_STATUS_CHANGED',
          'HANDOVER_CREATED',
          'HANDOVER_ACKNOWLEDGED',
          'DISASTER_MODE_ACTIVATED',
          'DISASTER_MODE_DEACTIVATED',
          'BLOOD_REQUEST_CREATED',
          'BLOOD_DONATION_OFFERED',
          'BLOOD_REQUEST_UPDATED',
          'BLOOD_DONATION_CONFIRMED',
          'MEDICINE_ORDER_CREATED',
          'MEDICINE_ORDER_UPDATED',
          'MEDICINE_DONATION_OFFERED',
          'MEDICINE_DONATION_REVIEWED',
          'MEDICINE_ASSISTANCE_UPDATED',
          'LAB_APPOINTMENT_CREATED',
          'LAB_APPOINTMENT_UPDATED',
          'LAB_RESULT_AVAILABLE',
          'PROVIDER_APPOINTMENT_CREATED',
          'PROVIDER_APPOINTMENT_UPDATED'
        )
      );
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_notifications_priority' AND conrelid = 'notifications'::regclass
  ) THEN
    ALTER TABLE notifications
      ADD CONSTRAINT chk_notifications_priority
      CHECK (priority IN ('LOW', 'NORMAL', 'HIGH', 'CRITICAL'));
  END IF;
END $$;

-- ----------------------------------------------------------------------------
-- 2. Unified Notification Outbox, Delivery Ledger, Push Tokens & Preferences
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS notification_events (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  event_key VARCHAR(160) NOT NULL UNIQUE,
  event_type VARCHAR(64) NOT NULL,
  category VARCHAR(32) NOT NULL
    CONSTRAINT chk_notification_events_category
    CHECK (category IN ('EMERGENCY', 'DISASTER', 'BLOOD', 'PHARMACY', 'LAB', 'PROVIDER', 'SYSTEM')),
  aggregate_type VARCHAR(64) NOT NULL,
  aggregate_id UUID,
  actor_id UUID REFERENCES users(id) ON DELETE SET NULL,
  payload JSONB NOT NULL DEFAULT '{}'::jsonb,
  processed_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_notification_events_unprocessed
  ON notification_events (created_at)
  WHERE processed_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_notification_events_aggregate
  ON notification_events (aggregate_type, aggregate_id);

CREATE TABLE IF NOT EXISTS notification_deliveries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  event_id UUID NOT NULL REFERENCES notification_events(id) ON DELETE CASCADE,
  notification_id UUID REFERENCES notifications(id) ON DELETE SET NULL,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  channel VARCHAR(24) NOT NULL
    CONSTRAINT chk_notification_deliveries_channel
    CHECK (channel IN ('IN_APP', 'WEBSOCKET', 'FCM')),
  status VARCHAR(32) NOT NULL
    CONSTRAINT chk_notification_deliveries_status
    CHECK (status IN (
      'PENDING',
      'RETRYING',
      'DELIVERED',
      'FAILED',
      'SKIPPED_NO_TOKEN',
      'SKIPPED_OFFLINE',
      'SKIPPED_PREFERENCE'
    )),
  attempt_count INTEGER NOT NULL DEFAULT 0
    CONSTRAINT chk_notification_deliveries_attempts CHECK (attempt_count >= 0),
  next_retry_at TIMESTAMPTZ,
  last_attempt_at TIMESTAMPTZ,
  delivered_at TIMESTAMPTZ,
  provider_message_id VARCHAR(200),
  last_error VARCHAR(500),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT uq_notification_delivery_recipient_channel UNIQUE (event_id, user_id, channel)
);

CREATE INDEX IF NOT EXISTS idx_notification_deliveries_retry
  ON notification_deliveries (next_retry_at)
  WHERE status IN ('PENDING', 'RETRYING');

CREATE TABLE IF NOT EXISTS user_push_tokens (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  platform VARCHAR(16) NOT NULL
    CONSTRAINT chk_user_push_tokens_platform CHECK (platform IN ('ANDROID', 'IOS', 'WEB')),
  fcm_token VARCHAR(512) NOT NULL UNIQUE,
  device_id VARCHAR(128),
  app_version VARCHAR(32),
  active BOOLEAN NOT NULL DEFAULT TRUE,
  last_seen_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_user_push_tokens_active
  ON user_push_tokens (user_id)
  WHERE active = TRUE;

CREATE TABLE IF NOT EXISTS user_notification_preferences (
  user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  push_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  emergency_sound_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  emergency_vibration_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  quiet_hours_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  quiet_hours_start TIME,
  quiet_hours_end TIME,
  blood_donation_alerts_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  pharmacy_alerts_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  lab_alerts_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ----------------------------------------------------------------------------
-- 3. Incident Binding, Hospital Capacity, Partner Linking & Handover Audit
-- ----------------------------------------------------------------------------
ALTER TABLE incidents ADD COLUMN IF NOT EXISTS assigned_hospital_id UUID REFERENCES hospitals(id) ON DELETE SET NULL;
ALTER TABLE incidents ADD COLUMN IF NOT EXISTS assigned_ambulance_id UUID REFERENCES ambulances(id) ON DELETE SET NULL;
ALTER TABLE incidents ADD COLUMN IF NOT EXISTS assigned_doctor_id UUID REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE incidents ADD COLUMN IF NOT EXISTS eta_to_scene_minutes INTEGER;
ALTER TABLE incidents ADD COLUMN IF NOT EXISTS eta_to_hospital_minutes INTEGER;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_incidents_eta_scene' AND conrelid = 'incidents'::regclass
  ) THEN
    ALTER TABLE incidents
      ADD CONSTRAINT chk_incidents_eta_scene
      CHECK (eta_to_scene_minutes IS NULL OR eta_to_scene_minutes >= 0);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_incidents_eta_hospital' AND conrelid = 'incidents'::regclass
  ) THEN
    ALTER TABLE incidents
      ADD CONSTRAINT chk_incidents_eta_hospital
      CHECK (eta_to_hospital_minutes IS NULL OR eta_to_hospital_minutes >= 0);
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_incidents_assigned_hospital
  ON incidents (assigned_hospital_id, status);

CREATE INDEX IF NOT EXISTS idx_incidents_assigned_doctor
  ON incidents (assigned_doctor_id)
  WHERE assigned_doctor_id IS NOT NULL;

ALTER TABLE hospital_partner_requests ADD COLUMN IF NOT EXISTS hospital_id UUID REFERENCES hospitals(id) ON DELETE SET NULL;
ALTER TABLE hospital_partner_requests ADD COLUMN IF NOT EXISTS reviewed_by UUID REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE hospital_partner_requests ADD COLUMN IF NOT EXISTS reviewed_at TIMESTAMPTZ;
ALTER TABLE hospital_partner_requests ADD COLUMN IF NOT EXISTS review_notes VARCHAR(500);
ALTER TABLE hospital_partner_requests ADD COLUMN IF NOT EXISTS latitude DOUBLE PRECISION;
ALTER TABLE hospital_partner_requests ADD COLUMN IF NOT EXISTS longitude DOUBLE PRECISION;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_hospital_partner_latitude' AND conrelid = 'hospital_partner_requests'::regclass
  ) THEN
    ALTER TABLE hospital_partner_requests
      ADD CONSTRAINT chk_hospital_partner_latitude
      CHECK (latitude IS NULL OR latitude BETWEEN -90 AND 90);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_hospital_partner_longitude' AND conrelid = 'hospital_partner_requests'::regclass
  ) THEN
    ALTER TABLE hospital_partner_requests
      ADD CONSTRAINT chk_hospital_partner_longitude
      CHECK (longitude IS NULL OR longitude BETWEEN -180 AND 180);
  END IF;
END $$;

ALTER TABLE hospitals ADD COLUMN IF NOT EXISTS er_beds_available INTEGER;
ALTER TABLE hospitals ADD COLUMN IF NOT EXISTS icu_beds_available INTEGER;
ALTER TABLE hospitals ADD COLUMN IF NOT EXISTS total_er_beds INTEGER;
ALTER TABLE hospitals ADD COLUMN IF NOT EXISTS total_icu_beds INTEGER;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_hospitals_er_beds_available' AND conrelid = 'hospitals'::regclass
  ) THEN
    ALTER TABLE hospitals
      ADD CONSTRAINT chk_hospitals_er_beds_available
      CHECK (er_beds_available IS NULL OR er_beds_available >= 0);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_hospitals_icu_beds_available' AND conrelid = 'hospitals'::regclass
  ) THEN
    ALTER TABLE hospitals
      ADD CONSTRAINT chk_hospitals_icu_beds_available
      CHECK (icu_beds_available IS NULL OR icu_beds_available >= 0);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_hospitals_total_er_beds' AND conrelid = 'hospitals'::regclass
  ) THEN
    ALTER TABLE hospitals
      ADD CONSTRAINT chk_hospitals_total_er_beds
      CHECK (total_er_beds IS NULL OR total_er_beds >= 0);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_hospitals_total_icu_beds' AND conrelid = 'hospitals'::regclass
  ) THEN
    ALTER TABLE hospitals
      ADD CONSTRAINT chk_hospitals_total_icu_beds
      CHECK (total_icu_beds IS NULL OR total_icu_beds >= 0);
  END IF;
END $$;

ALTER TABLE medical_handovers ADD COLUMN IF NOT EXISTS acknowledged_by UUID REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE medical_handovers ADD COLUMN IF NOT EXISTS assigned_doctor_id UUID REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE medical_handovers ADD COLUMN IF NOT EXISTS handover_notes VARCHAR(1000);

-- ----------------------------------------------------------------------------
-- 4. Organization Ownership & Verification Queues (Pharmacies, Blood Banks,
--    Laboratories, Medical Providers)
-- ----------------------------------------------------------------------------
ALTER TABLE pharmacies ADD COLUMN IF NOT EXISTS owner_user_id UUID REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE pharmacies ADD COLUMN IF NOT EXISTS verification_status VARCHAR(24) NOT NULL DEFAULT 'VERIFIED';
ALTER TABLE pharmacies ADD COLUMN IF NOT EXISTS verified_by UUID REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE pharmacies ADD COLUMN IF NOT EXISTS verified_at TIMESTAMPTZ;

ALTER TABLE blood_banks ADD COLUMN IF NOT EXISTS owner_user_id UUID REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE blood_banks ADD COLUMN IF NOT EXISTS verification_status VARCHAR(24) NOT NULL DEFAULT 'VERIFIED';
ALTER TABLE blood_banks ADD COLUMN IF NOT EXISTS verified_by UUID REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE blood_banks ADD COLUMN IF NOT EXISTS verified_at TIMESTAMPTZ;

ALTER TABLE laboratories ADD COLUMN IF NOT EXISTS owner_user_id UUID REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE laboratories ADD COLUMN IF NOT EXISTS verification_status VARCHAR(24) NOT NULL DEFAULT 'VERIFIED';
ALTER TABLE laboratories ADD COLUMN IF NOT EXISTS verified_by UUID REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE laboratories ADD COLUMN IF NOT EXISTS verified_at TIMESTAMPTZ;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_pharmacies_verification_status' AND conrelid = 'pharmacies'::regclass
  ) THEN
    ALTER TABLE pharmacies
      ADD CONSTRAINT chk_pharmacies_verification_status
      CHECK (verification_status IN ('PENDING', 'VERIFIED', 'DECLINED'));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_blood_banks_verification_status' AND conrelid = 'blood_banks'::regclass
  ) THEN
    ALTER TABLE blood_banks
      ADD CONSTRAINT chk_blood_banks_verification_status
      CHECK (verification_status IN ('PENDING', 'VERIFIED', 'DECLINED'));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_laboratories_verification_status' AND conrelid = 'laboratories'::regclass
  ) THEN
    ALTER TABLE laboratories
      ADD CONSTRAINT chk_laboratories_verification_status
      CHECK (verification_status IN ('PENDING', 'VERIFIED', 'DECLINED'));
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_pharmacies_owner ON pharmacies (owner_user_id) WHERE owner_user_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_blood_banks_owner ON blood_banks (owner_user_id) WHERE owner_user_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_laboratories_owner ON laboratories (owner_user_id) WHERE owner_user_id IS NOT NULL;

ALTER TABLE medical_providers ADD COLUMN IF NOT EXISTS owner_user_id UUID REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE medical_providers ADD COLUMN IF NOT EXISTS on_duty BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE medical_providers ADD COLUMN IF NOT EXISTS consultation_fee NUMERIC(10, 2);
ALTER TABLE medical_providers ADD COLUMN IF NOT EXISTS bio VARCHAR(1000);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_medical_providers_fee' AND conrelid = 'medical_providers'::regclass
  ) THEN
    ALTER TABLE medical_providers
      ADD CONSTRAINT chk_medical_providers_fee
      CHECK (consultation_fee IS NULL OR consultation_fee >= 0);
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_medical_providers_owner
  ON medical_providers (owner_user_id)
  WHERE owner_user_id IS NOT NULL;

-- ----------------------------------------------------------------------------
-- 5. Blood Donor Profiles, Donation Offers & Blood Request Lifecycle
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS blood_donor_profiles (
  user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  reported_blood_group VARCHAR(8) NOT NULL
    CONSTRAINT chk_blood_donor_group
    CHECK (reported_blood_group IN ('A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-')),
  available BOOLEAN NOT NULL DEFAULT FALSE,
  last_donation_date DATE,
  latitude DOUBLE PRECISION
    CONSTRAINT chk_blood_donor_lat CHECK (latitude IS NULL OR latitude BETWEEN -90 AND 90),
  longitude DOUBLE PRECISION
    CONSTRAINT chk_blood_donor_lng CHECK (longitude IS NULL OR longitude BETWEEN -180 AND 180),
  location GEOGRAPHY(POINT, 4326),
  eligibility_disclaimer_accepted BOOLEAN NOT NULL DEFAULT FALSE,
  notes VARCHAR(500),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_blood_donor_match
  ON blood_donor_profiles (available, reported_blood_group);

CREATE INDEX IF NOT EXISTS idx_blood_donor_location
  ON blood_donor_profiles USING GIST (location);

DROP TRIGGER IF EXISTS trg_blood_donor_geography ON blood_donor_profiles;
CREATE TRIGGER trg_blood_donor_geography
  BEFORE INSERT OR UPDATE OF latitude, longitude ON blood_donor_profiles
  FOR EACH ROW EXECUTE FUNCTION smartaid_set_geography();

CREATE TABLE IF NOT EXISTS blood_donation_offers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  donor_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  blood_bank_id UUID REFERENCES blood_banks(id) ON DELETE SET NULL,
  blood_request_id UUID REFERENCES blood_requests(id) ON DELETE SET NULL,
  reported_blood_group VARCHAR(8) NOT NULL
    CONSTRAINT chk_blood_offer_group
    CHECK (reported_blood_group IN ('A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-')),
  units_offered INTEGER NOT NULL DEFAULT 1
    CONSTRAINT chk_blood_offer_units CHECK (units_offered BETWEEN 1 AND 2),
  status VARCHAR(32) NOT NULL DEFAULT 'OFFERED'
    CONSTRAINT chk_blood_offer_status
    CHECK (status IN ('OFFERED', 'SCHEDULED', 'SCREENING_PENDING', 'COMPLETED', 'DEFERRED', 'CANCELLED')),
  appointment_at TIMESTAMPTZ,
  staff_notes VARCHAR(500),
  verified_by UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_blood_offers_donor
  ON blood_donation_offers (donor_user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_blood_offers_bank_status
  ON blood_donation_offers (blood_bank_id, status);

ALTER TABLE blood_requests ADD COLUMN IF NOT EXISTS inventory_deducted BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE blood_requests ADD COLUMN IF NOT EXISTS reviewed_by UUID REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE blood_requests ADD COLUMN IF NOT EXISTS reviewed_at TIMESTAMPTZ;
ALTER TABLE blood_requests ADD COLUMN IF NOT EXISTS rejection_reason VARCHAR(500);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_blood_requests_status' AND conrelid = 'blood_requests'::regclass
  ) THEN
    ALTER TABLE blood_requests
      ADD CONSTRAINT chk_blood_requests_status
      CHECK (status IN ('PENDING', 'APPROVED', 'ALLOCATED', 'PARTIAL', 'DISPATCHED', 'FULFILLED', 'REJECTED', 'CANCELLED'));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_blood_requests_urgency' AND conrelid = 'blood_requests'::regclass
  ) THEN
    ALTER TABLE blood_requests
      ADD CONSTRAINT chk_blood_requests_urgency
      CHECK (urgency IN ('STANDARD', 'ROUTINE', 'URGENT', 'STAT', 'CRITICAL'));
  END IF;
END $$;

-- ----------------------------------------------------------------------------
-- 6. Pharmacy Catalog Metadata, Rx Verification, Medicine Donations & Assistance
-- ----------------------------------------------------------------------------
ALTER TABLE medicines ADD COLUMN IF NOT EXISTS strength VARCHAR(64);
ALTER TABLE medicines ADD COLUMN IF NOT EXISTS category VARCHAR(64);
ALTER TABLE medicines ADD COLUMN IF NOT EXISTS manufacturer VARCHAR(120);

UPDATE medicines
SET
  strength = COALESCE(strength, CASE
    WHEN name ILIKE 'Amoxicillin 500mg%' THEN '500mg'
    WHEN name ILIKE 'Paracetamol 500mg%' THEN '500mg'
    WHEN name = 'Sterile Compression Gauze Roll' THEN '4 in'
    WHEN name = 'Trauma Bleeding-Control First-Aid Kit' THEN 'Standard Kit'
    ELSE strength
  END),
  category = COALESCE(category, CASE
    WHEN name ILIKE 'Amoxicillin%' THEN 'ANTIBIOTIC'
    WHEN name ILIKE 'Paracetamol%' THEN 'ANALGESIC'
    WHEN name = 'Sterile Compression Gauze Roll' THEN 'FIRST_AID_WOUND_CARE'
    WHEN name = 'Trauma Bleeding-Control First-Aid Kit' THEN 'TRAUMA_EMERGENCY_KIT'
    WHEN is_emergency_supply THEN 'EMERGENCY_SUPPLY'
    ELSE 'GENERAL'
  END)
WHERE strength IS NULL OR category IS NULL;

ALTER TABLE medicine_orders ADD COLUMN IF NOT EXISTS prescription_reference VARCHAR(500);
ALTER TABLE medicine_orders ADD COLUMN IF NOT EXISTS prescription_verified BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE medicine_orders ADD COLUMN IF NOT EXISTS prescription_verified_by UUID REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE medicine_orders ADD COLUMN IF NOT EXISTS prescription_verified_at TIMESTAMPTZ;
ALTER TABLE medicine_orders ADD COLUMN IF NOT EXISTS rejection_reason VARCHAR(500);
ALTER TABLE medicine_orders ADD COLUMN IF NOT EXISTS total_price NUMERIC(10, 2);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_medicine_orders_status' AND conrelid = 'medicine_orders'::regclass
  ) THEN
    ALTER TABLE medicine_orders
      ADD CONSTRAINT chk_medicine_orders_status
      CHECK (order_status IN (
        'PLACED',
        'CONFIRMED',
        'RX_PENDING',
        'APPROVED',
        'DISPENSED',
        'DISPATCHED',
        'COMPLETED',
        'REJECTED',
        'CANCELLED'
      ));
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_medicine_orders_pharmacy_status
  ON medicine_orders (pharmacy_id, order_status, created_at DESC);

CREATE TABLE IF NOT EXISTS medicine_donations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  donor_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  pharmacy_id UUID NOT NULL REFERENCES pharmacies(id) ON DELETE CASCADE,
  medicine_id UUID REFERENCES medicines(id) ON DELETE SET NULL,
  medicine_name VARCHAR(160) NOT NULL,
  active_ingredient VARCHAR(160),
  dosage_form VARCHAR(64),
  strength VARCHAR(64),
  quantity INTEGER NOT NULL
    CONSTRAINT chk_medicine_donations_qty CHECK (quantity > 0),
  allocated_quantity INTEGER NOT NULL DEFAULT 0
    CONSTRAINT chk_medicine_donations_allocated_qty CHECK (allocated_quantity >= 0 AND allocated_quantity <= quantity),
  batch_number VARCHAR(64),
  expiry_date DATE NOT NULL,
  sealed_packaging_confirmed BOOLEAN NOT NULL DEFAULT FALSE,
  is_prescription_medicine BOOLEAN NOT NULL DEFAULT FALSE,
  status VARCHAR(32) NOT NULL DEFAULT 'SUBMITTED'
    CONSTRAINT chk_medicine_donations_status
    CHECK (status IN (
      'SUBMITTED',
      'INSPECTION_SCHEDULED',
      'APPROVED_STOCKED',
      'ALLOCATED',
      'REJECTED',
      'EXPIRED_BLOCKED'
    )),
  rejection_reason VARCHAR(500),
  reviewed_by UUID REFERENCES users(id) ON DELETE SET NULL,
  reviewed_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_medicine_donations_pharmacy_status
  ON medicine_donations (pharmacy_id, status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_medicine_donations_donor
  ON medicine_donations (donor_user_id, created_at DESC);

CREATE TABLE IF NOT EXISTS medicine_assistance_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  beneficiary_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  pharmacy_id UUID REFERENCES pharmacies(id) ON DELETE SET NULL,
  medicine_id UUID REFERENCES medicines(id) ON DELETE SET NULL,
  requested_medicine_name VARCHAR(160) NOT NULL,
  quantity_requested INTEGER NOT NULL DEFAULT 1
    CONSTRAINT chk_medicine_assistance_qty CHECK (quantity_requested > 0),
  prescription_reference VARCHAR(500),
  justification_notes VARCHAR(1000),
  status VARCHAR(32) NOT NULL DEFAULT 'PENDING'
    CONSTRAINT chk_medicine_assistance_status
    CHECK (status IN (
      'PENDING',
      'UNDER_REVIEW',
      'ALLOCATED',
      'READY_FOR_PICKUP',
      'FULFILLED',
      'REJECTED',
      'CANCELLED'
    )),
  allocated_donation_id UUID REFERENCES medicine_donations(id) ON DELETE SET NULL,
  reviewed_by UUID REFERENCES users(id) ON DELETE SET NULL,
  review_notes VARCHAR(500),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_medicine_assistance_beneficiary
  ON medicine_assistance_requests (beneficiary_user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_medicine_assistance_status
  ON medicine_assistance_requests (pharmacy_id, status);

-- ----------------------------------------------------------------------------
-- 7. Laboratory Services Catalog, Home Collection & Results Workflow
-- ----------------------------------------------------------------------------
ALTER TABLE lab_services ADD COLUMN IF NOT EXISTS preparation_instructions VARCHAR(1000);
ALTER TABLE lab_services ADD COLUMN IF NOT EXISTS available BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE lab_services ADD COLUMN IF NOT EXISTS home_collection_supported BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE lab_services ADD COLUMN IF NOT EXISTS sample_type VARCHAR(64);

UPDATE lab_services
SET
  category = 'CBC',
  sample_type = COALESCE(sample_type, 'Whole Blood (EDTA)'),
  preparation_instructions = COALESCE(preparation_instructions, 'No fasting required. Stay hydrated prior to sample collection.'),
  home_collection_supported = TRUE
WHERE service_name = 'Complete Blood Count (CBC)'
  AND (category IS NULL OR UPPER(category) = 'HEMATOLOGY');

UPDATE lab_services
SET
  sample_type = COALESCE(sample_type, 'Serum / Plasma'),
  preparation_instructions = COALESCE(preparation_instructions, 'No special fasting required. Bring clinical notes if available.'),
  home_collection_supported = FALSE
WHERE service_name = 'Cardiac Troponin-I Rapid Panel'
  AND (sample_type IS NULL OR preparation_instructions IS NULL);

INSERT INTO lab_services (
  laboratory_id,
  service_name,
  category,
  turnaround_hours,
  price,
  preparation_instructions,
  available,
  home_collection_supported,
  sample_type
)
SELECT
  lab.id,
  seed.service_name,
  seed.category,
  seed.turnaround_hours,
  seed.price,
  seed.preparation_instructions,
  TRUE,
  seed.home_collection_supported,
  seed.sample_type
FROM (
  SELECT id FROM laboratories WHERE verified = TRUE ORDER BY created_at ASC LIMIT 1
) AS lab
CROSS JOIN (
  VALUES
    ('Complete Blood Count (CBC)', 'CBC', 4, 150.00::numeric(10,2), 'No fasting required. Stay hydrated prior to sample collection.', TRUE, 'Whole Blood (EDTA)'),
    ('Fasting Blood Glucose & HbA1c Panel', 'GLUCOSE', 4, 180.00::numeric(10,2), 'Fast for 8 to 12 hours (water permitted) prior to morning sample collection.', TRUE, 'Fluoride Plasma / EDTA'),
    ('Kidney Function Panel (Creatinine, Urea, eGFR)', 'KIDNEY_FUNCTION', 6, 240.00::numeric(10,2), 'No strict fasting required; stay normally hydrated before blood draw.', TRUE, 'Serum'),
    ('Liver Function Panel (ALT, AST, Bilirubin, Albumin)', 'LIVER_FUNCTION', 6, 260.00::numeric(10,2), 'Fast for 8 hours before sample collection; avoid alcohol for 24 hours.', TRUE, 'Serum'),
    ('Lipid Profile (Cholesterol, HDL, LDL, Triglycerides)', 'LIPID_PROFILE', 6, 220.00::numeric(10,2), 'Fast for 9 to 12 hours (water only) before sample collection.', TRUE, 'Serum'),
    ('Thyroid Function Panel (TSH, Free T3, Free T4)', 'THYROID', 12, 340.00::numeric(10,2), 'No fasting required; morning collection preferred before daily thyroid dose.', TRUE, 'Serum')
) AS seed(service_name, category, turnaround_hours, price, preparation_instructions, home_collection_supported, sample_type)
WHERE NOT EXISTS (
  SELECT 1
  FROM lab_services existing
  WHERE existing.laboratory_id = lab.id
    AND UPPER(COALESCE(existing.category, '')) = seed.category
);

ALTER TABLE lab_appointments ADD COLUMN IF NOT EXISTS home_collection BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE lab_appointments ADD COLUMN IF NOT EXISTS collection_address VARCHAR(255);
ALTER TABLE lab_appointments ADD COLUMN IF NOT EXISTS result_file_url VARCHAR(500);
ALTER TABLE lab_appointments ADD COLUMN IF NOT EXISTS result_metrics JSONB;
ALTER TABLE lab_appointments ADD COLUMN IF NOT EXISTS clinician_disclaimer VARCHAR(500);
ALTER TABLE lab_appointments ADD COLUMN IF NOT EXISTS verified_by UUID REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE lab_appointments ADD COLUMN IF NOT EXISTS completed_at TIMESTAMPTZ;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_lab_appointments_status' AND conrelid = 'lab_appointments'::regclass
  ) THEN
    ALTER TABLE lab_appointments
      ADD CONSTRAINT chk_lab_appointments_status
      CHECK (status IN ('BOOKED', 'CONFIRMED', 'SAMPLE_COLLECTED', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED'));
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_lab_appointments_lab_status
  ON lab_appointments (laboratory_id, status, scheduled_at);
