# Smart Aid — Role & Permission Matrix (Reconciled, M0 / R1)

**Seeded Roles (9):** `USER`, `VOLUNTEER`, `EMS`, `ADMIN`, `HOSPITAL`, `PHARMACIST`, `LAB_STAFF`, `BLOOD_BANK_STAFF`, `DOCTOR`.  
**Registration Rules (`AuthService`):** Public `POST /api/auth/register` only accepts `CITIZEN` (`USER`), `VOLUNTEER` (`USER + VOLUNTEER`, `verified=false`), or `HOSPITAL` (`USER + HOSPITAL` + `PENDING` `hospital_partner_requests`). Self-assignment of `EMS`, `ADMIN`, `PHARMACIST`, `LAB_STAFF`, `BLOOD_BANK_STAFF`, or `DOCTOR` is blocked (`ADMIN` role management only).  
**Account Verification (`JwtAuthenticationFilter` & `WebSocketAuthorizationInterceptor`):** Both HTTP and STOMP `CONNECT` enforce `users.existsByIdAndEnabledTrue(userId)` (fail-closed).

---

## 1. Module & Endpoint Access Matrix

| Module | Endpoints | `@PreAuthorize` Enforcement | Service-Level & `OrganizationAccessGuard` Checks |
|---|---|---|---|
| **Auth & Users** | `/api/auth/**`, `/api/users/me`, `/api/hospital-partner/me` | Public (`/api/auth/**`), `isAuthenticated()` (`/users/me`), `hasRole('HOSPITAL')` (`/hospital-partner/me`) | `AuthRateLimitFilter` (`10/60s` per IP+path+principal, `60/60s` per IP); `8 KB` max body |
| **Incidents** | `/api/incidents/**` | `isAuthenticated()`; `POST /{id}/accept` -> `hasRole('VOLUNTEER')` | `detail()`: reporter, assigned volunteer, assigned doctor, approved assigned hospital, or `EMS`/`ADMIN`. `status`: `EMS`/`ADMIN` any valid transition; reporter only `CANCELLED` from `NEW`/`SEARCHING`. |
| **EMS & Dispatch** | `/api/ems/**`, `/api/smart-dispatch/**` | `hasAnyRole('EMS','ADMIN')`; `assign-doctor` -> `hasAnyRole('EMS','ADMIN','HOSPITAL')` | `HOSPITAL` calling `assign-doctor` is scoped via `requireVerifiedHospitalId` to incidents routed to its own `hospital_id`. |
| **Hospitals & Smart ER** | `/api/hospitals/**`, `/api/smart-er/**` | `GET /hospitals`, `GET /hospitals/{id}` -> `isAuthenticated()`; `GET /me/cases` -> `hasRole('HOSPITAL')`; `POST /me/cases/{id}/acknowledge` -> `hasAnyRole('HOSPITAL','ADMIN')`; `PATCH /capacity`, `/capabilities` -> `hasAnyRole('HOSPITAL','EMS','ADMIN')`; Smart ER recs -> `hasAnyRole('EMS','ADMIN')` | `HOSPITAL` role on `/me/cases`, `/acknowledge`, `/capacity`, `/capabilities` enforced by `OrganizationAccessGuard.assertHospitalAccess` / `requireVerifiedHospitalId`. |
| **Volunteers** | `/api/volunteers/**` | `POST /me/onboarding` -> `isAuthenticated()`; all other endpoints -> `hasRole('VOLUNTEER')` | Verified+available+certified+skill-matched volunteer required for mission acceptance & Smart Dispatch. |
| **Disaster** | `/api/disaster/**` | `GET /status` -> `isAuthenticated()`; `GET /overview`, `PATCH /triage` -> `hasAnyRole('EMS','ADMIN','VOLUNTEER')`; `POST /activate`, `/deactivate` -> `hasAnyRole('EMS','ADMIN')` | Persisted singleton `disaster_mode_state (id = 1)`. |
| **Resources & Map** | `/api/aed-devices/**`, `/api/ambulances/**`, `/api/map/**` | Reads & map -> `isAuthenticated()`; `GET /ambulances/{id}/tracking` -> `hasAnyRole('EMS','ADMIN','HOSPITAL')`; writes -> `hasAnyRole('EMS','ADMIN')` | `MapService` filters incident/responder visibility by `roleScope` (`ADMIN`/`EMS` vs `VOLUNTEER` vs `USER`). |
| **Notifications & Profile** | `/api/notifications/**`, `/api/medical-profile`, `/api/emergency-contacts/**` | `isAuthenticated()` | Strictly scoped to caller's own `principalUserId`. |
| **Admin** | `/api/admin/**` | `hasRole('ADMIN')` | Includes `GET /organizations/pending` and `POST /organizations/{orgType}/{id}/verify` (M1). |
| **Analytics & Training** | `/api/analytics/**`, `/api/training/**` | `/dashboard` -> `EMS,ADMIN,VOLUNTEER`; `/research/**` -> `EMS,ADMIN`; `/sandbox-status` & `/training/**` -> `isAuthenticated()` | — |
| **Blood Bank (M1 Guarded)** | `/api/blood-banks/**`, `/api/blood-requests/**`, `/api/blood-donors/me`, `/api/blood-donation-offers/**` | Directory/inventory search & citizen donor/request/offer self-service -> `isAuthenticated()`; bank/stock/offer writes & matching -> `hasAnyRole('BLOOD_BANK_STAFF','HOSPITAL','ADMIN')` as specified | **M1:** `OrganizationAccessGuard.assertBloodBankOwner` scopes `BLOOD_BANK_STAFF` writes/queues to owned `blood_banks.owner_user_id`; donor self-cancel allowed on own offer. |
| **Pharmacy & Deliveries (M1 Guarded)** | `/api/pharmacies/**`, `/api/medicines/**`, `/api/medicine-donations/**`, `/api/medicine-assistance-requests/**`, `/api/medical-deliveries/**` | Directory/search/own orders/donations/assistance -> `isAuthenticated()`; pharmacy/medicine/stock/Rx-verify/review/allocate/delivery writes -> `hasAnyRole('PHARMACIST','ADMIN')` | **M1:** `assertPharmacyOwner` scopes `PHARMACIST` writes/queues; `assertDeliveryTrackAccess` restricts `GET /track/{code}` to order owner, owning pharmacist, `EMS`, or `ADMIN`. |
| **Laboratory (M1 Guarded)** | `/api/laboratories/**`, `/api/lab-appointments/**` | Directory/services/own booking/mine -> `isAuthenticated()`; lab/service/status -> `hasAnyRole('LAB_STAFF','ADMIN')`; results & file upload -> `hasAnyRole('LAB_STAFF','DOCTOR','ADMIN')` | **M1:** `assertLabOwner` & `assertLabResultAuthor` scope `LAB_STAFF` to owned labs; `GET /{appId}/result-file` & `/report` restricted to patient, owning lab, assigned doctor, or `ADMIN`. |
| **Medical Providers & Handovers (M1 Guarded)** | `/api/medical-providers/**`, `/api/provider-appointments/**`, `/api/doctors/me/cases`, `/api/handovers/**` | Directory/own booking -> `isAuthenticated()`; provider/duty/cases/appointments -> `hasAnyRole('DOCTOR','ADMIN')` (`/me` & `/me/duty` & `/doctors/me/cases` -> `DOCTOR`); handovers create -> `EMS,ADMIN`, read -> `HOSPITAL,EMS,DOCTOR,ADMIN`, ack -> `HOSPITAL,DOCTOR,ADMIN` | **M1:** `assertProviderOwner` scopes `DOCTOR` to owned `medical_providers.owner_user_id`; `HOSPITAL` handover access scoped to `receiving_hospital_id == verifiedHospitalId`. |

---

## 2. Mandatory Safety Prototype Disclaimers (EN + AR Across Web & Mobile)

- **Platform-Wide:** Research and coordination prototype only; never a certified medical device or replacement for official emergency numbers (`123` / `911`).
- **Blood:** Preliminary ABO/Rh compatibility matching only; formal crossmatch and donor clinical screening remain with licensed blood-bank clinicians.
- **Pharmacy:** No expired or unsealed medicine donations (`@Future expiryDate`, `@AssertTrue sealedPackagingConfirmed`, `EXPIRED_BLOCKED` guard); no peer-to-peer prescription medicine distribution; pharmacist Rx verification required (`RX_PENDING` -> `APPROVED`).
- **Laboratory:** Non-diagnostic result display (`clinicianDisclaimer`); formal interpretation requires a licensed clinician.
- **Smart ER & Maps:** Decision support and estimated travel only (`OSRM_PUBLIC` / `HAVERSINE_FALLBACK`); no live traffic telemetry or guaranteed arrival times.
