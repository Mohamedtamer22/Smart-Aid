# API contract

Derived from the source at `main` `17eb39a` (READ-ONLY). Full endpoint inventory (117 mappings, script-extracted): `../API_ENDPOINTS_GENERATED.md`.

## Authentication
- Bearer JWT on every endpoint except `/api/auth/**` (public per `SecurityConfig`).
- Roles come from the JWT `roles` claim, prefixed `ROLE_`. Seeded roles: USER, VOLUNTEER, EMS, ADMIN, HOSPITAL, PHARMACIST, LAB_STAFF, BLOOD_BANK_STAFF, DOCTOR.
- Public registration assigns only citizen/volunteer-type roles (see `docs/SECURITY_REVIEW.md`).
- Token lifetime: configured by `ACCESS_TOKEN_MINUTES` (24h default on `main`; 60 min on the closed `fixes/smartaid-review` branch).

## Conventions
- Base path `/api`, JSON in/out, controllers consume and return DTOs (no entities on the wire).
- Error body: `{timestamp, status, code, message, path, traceId}`.
- `POST /api/incidents` accepts an optional `Idempotency-Key` header; without it, retries can create duplicates (known issue A12).
- Authorization is enforced per endpoint with `@PreAuthorize` and, for some flows, additional checks inside services (ownership, assignment). See `ROLE_PERMISSION_MATRIX.md`.

## Stability rules going forward
- Existing endpoint paths and response DTO field names are frozen once clients (mobile, web) depend on them; add new fields, do not rename.
- New endpoints must declare access explicitly with `@PreAuthorize`; "any authenticated user" must be a deliberate choice, not an omission.
