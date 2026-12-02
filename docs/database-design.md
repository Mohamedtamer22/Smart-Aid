# Database design

Flyway migration `V1__initial_schema.sql` creates UUID-keyed normalized tables for identities/roles, refresh tokens, medical data, incidents and immutable status history, volunteer credentials, hospital capabilities/resources, ambulance tracking, emergency responses, AED resources, notifications, training, audit logs, and settings.

`V3__volunteer_response_workflow.sql` adds mission arrival/update timestamps and a constrained volunteer mission status (`ACCEPTED`, `ARRIVED`, `COMPLETED`, `CANCELLED`). `V8__connected_healthcare_and_multi_responder.sql` replaces the single-responder incident unique constraint with composite `(incident_id, volunteer_id)` plus `task_type`/`task_notes` (supporting multi-responder coordination up to 3 active responders) and adds connected healthcare tables (`pharmacies`, `medicines`, `pharmacy_inventory`, `medicine_orders`, `blood_banks`, `blood_inventory`, `blood_requests`, `laboratories`, `lab_services`, `lab_appointments`, `medical_providers`, `provider_appointments`, `medical_deliveries`, `medical_handovers`).

`V9__map_disaster_persistence_and_spatial_alignment.sql` adds the database-persisted singleton `disaster_mode_state` table, mass-casualty `triage_tag`/`triage_notes` columns + partial index on `incidents`, and PostGIS `GEOGRAPHY(POINT, 4326)` columns with GIST indexes and `smartaid_set_geography()` triggers across `pharmacies`, `blood_banks`, `laboratories`, and `medical_providers`. All earlier migrations `V1`–`V8` remain unmodified to preserve existing Flyway checksums.

Concurrent volunteer acceptance (`VolunteerService.accept`) and multi-responder dispatch (`EmsService.assignResponders`) acquire pessimistic write row locks in strict deterministic order (`Incident` first, then `VolunteerProfile` sorted by UUID) to prevent cross-incident double assignment and AB-BA deadlocks.

Latitude/longitude inputs are constrained to valid ranges. Database triggers derive PostGIS `geography(Point,4326)` columns, and GIST indexes support nearby incident, hospital, ambulance, and AED search. JPA DTOs expose coordinates, never persistence entities.

PostGIS and `pgcrypto` extensions must be enabled by a locally privileged database owner before migration. The schema contains no real hospital, AED, or patient seed data; operational data must be verified by its accountable source.
