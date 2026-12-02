-- ====================================================================
-- Smart Aid V9: Disaster Persistence, Incident Triage Tags & V8 Spatial Alignment
-- ====================================================================

-- 1. Singleton Disaster Mode Operational State
CREATE TABLE IF NOT EXISTS disaster_mode_state (
  id SMALLINT PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  active BOOLEAN NOT NULL DEFAULT FALSE,
  disaster_type VARCHAR(64) NOT NULL DEFAULT 'NONE',
  disaster_level VARCHAR(32) NOT NULL DEFAULT 'NORMAL',
  affected_area VARCHAR(255) NOT NULL DEFAULT 'N/A',
  center_lat DOUBLE PRECISION CHECK (center_lat IS NULL OR center_lat BETWEEN -90 AND 90),
  center_lng DOUBLE PRECISION CHECK (center_lng IS NULL OR center_lng BETWEEN -180 AND 180),
  radius_km DOUBLE PRECISION CHECK (radius_km IS NULL OR radius_km >= 0),
  notes VARCHAR(1000),
  activated_by UUID REFERENCES users(id) ON DELETE SET NULL,
  activated_at TIMESTAMPTZ,
  deactivated_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO disaster_mode_state (id, active, disaster_type, disaster_level, affected_area)
VALUES (1, FALSE, 'NONE', 'NORMAL', 'N/A')
ON CONFLICT (id) DO NOTHING;

-- 2. Persistent START Triage Tags on Incidents (RED, YELLOW, GREEN, BLACK)
ALTER TABLE incidents ADD COLUMN IF NOT EXISTS triage_tag VARCHAR(16);
ALTER TABLE incidents ADD COLUMN IF NOT EXISTS triage_notes VARCHAR(500);
ALTER TABLE incidents ADD COLUMN IF NOT EXISTS triage_updated_by UUID REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE incidents ADD COLUMN IF NOT EXISTS triage_updated_at TIMESTAMPTZ;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'chk_incidents_triage_tag'
  ) THEN
    ALTER TABLE incidents
      ADD CONSTRAINT chk_incidents_triage_tag
      CHECK (triage_tag IS NULL OR triage_tag IN ('RED', 'YELLOW', 'GREEN', 'BLACK'));
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_incidents_triage_tag ON incidents(triage_tag) WHERE triage_tag IS NOT NULL;

-- 3. Spatial Geography Alignment on V8 Location-Bearing Healthcare Tables
ALTER TABLE pharmacies ADD COLUMN IF NOT EXISTS location GEOGRAPHY(POINT, 4326);
ALTER TABLE blood_banks ADD COLUMN IF NOT EXISTS location GEOGRAPHY(POINT, 4326);
ALTER TABLE laboratories ADD COLUMN IF NOT EXISTS location GEOGRAPHY(POINT, 4326);
ALTER TABLE medical_providers ADD COLUMN IF NOT EXISTS location GEOGRAPHY(POINT, 4326);

UPDATE pharmacies
SET location = ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography
WHERE location IS NULL AND latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180;

UPDATE blood_banks
SET location = ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography
WHERE location IS NULL AND latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180;

UPDATE laboratories
SET location = ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography
WHERE location IS NULL AND latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180;

UPDATE medical_providers
SET location = ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography
WHERE location IS NULL AND latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180;

CREATE INDEX IF NOT EXISTS idx_pharmacies_location ON pharmacies USING GIST(location);
CREATE INDEX IF NOT EXISTS idx_blood_banks_location ON blood_banks USING GIST(location);
CREATE INDEX IF NOT EXISTS idx_laboratories_location ON laboratories USING GIST(location);
CREATE INDEX IF NOT EXISTS idx_medical_providers_location ON medical_providers USING GIST(location);

DROP TRIGGER IF EXISTS trg_pharmacy_geography ON pharmacies;
CREATE TRIGGER trg_pharmacy_geography
  BEFORE INSERT OR UPDATE OF latitude, longitude ON pharmacies
  FOR EACH ROW EXECUTE FUNCTION smartaid_set_geography();

DROP TRIGGER IF EXISTS trg_blood_bank_geography ON blood_banks;
CREATE TRIGGER trg_blood_bank_geography
  BEFORE INSERT OR UPDATE OF latitude, longitude ON blood_banks
  FOR EACH ROW EXECUTE FUNCTION smartaid_set_geography();

DROP TRIGGER IF EXISTS trg_laboratory_geography ON laboratories;
CREATE TRIGGER trg_laboratory_geography
  BEFORE INSERT OR UPDATE OF latitude, longitude ON laboratories
  FOR EACH ROW EXECUTE FUNCTION smartaid_set_geography();

DROP TRIGGER IF EXISTS trg_medical_provider_geography ON medical_providers;
CREATE TRIGGER trg_medical_provider_geography
  BEFORE INSERT OR UPDATE OF latitude, longitude ON medical_providers
  FOR EACH ROW EXECUTE FUNCTION smartaid_set_geography();
