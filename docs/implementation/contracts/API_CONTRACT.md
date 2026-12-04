# Smart Aid — Unified REST API Contract (Reconciled, M0 / R1)

**Base Path:** `/api` (plus `/actuator/health`, `/actuator/info`, `/v3/api-docs/**`, `/swagger-ui/**`, `/swagger-ui.html`, `/ws`)  
**Content Type:** `application/json; charset=utf-8` (except `POST/GET /api/lab-appointments/{appId}/result-file`)  
**Live Verified Endpoints:** **135 REST mappings across 24 Spring Boot controllers** (`../API_ENDPOINTS_GENERATED.md`)  
**Target Post-M1 Total:** **161 REST mappings** (+26 Phase 7 mappings + 3 extended request/response contracts)  
**Prototype Framing (`AGENTS.md` #1):** Smart Aid is strictly a safety-aware research and coordination prototype, never a certified medical device, diagnostic engine, or replacement for official emergency numbers (`123` / `911`).

---

## 1. Global Protocol, Security & Backward-Compatibility Rules

1. **Authentication & RBAC:**
   - Public routes (`SecurityConfig`): `/api/auth/**`, `/v3/api-docs/**`, `/swagger-ui/**`, `/swagger-ui.html` *(added in M1)*, `/actuator/health`, `/ws/**`.
   - All other routes require `Authorization: Bearer <accessToken>`. `JwtAuthenticationFilter` verifies HMAC-SHA256 signature, expiry, and `users.existsByIdAndEnabledTrue(userId)` (fail-closed on DB errors).
   - Seeded roles (`ROLE_*`): `USER`, `VOLUNTEER`, `EMS`, `ADMIN`, `HOSPITAL`, `PHARMACIST`, `LAB_STAFF`, `BLOOD_BANK_STAFF`, `DOCTOR`.
   - Rate limiter (`AuthRateLimitFilter`): `10 req/60s` per `(remoteAddr + path + email/tokenPrefix)` and `60 req/60s` per `remoteAddr` on `/api/auth/{login,register,refresh}`. Max body `8 KB` (`413 REQUEST_TOO_LARGE`).
2. **Standard Error Envelope (`GlobalExceptionHandler` -> `ApiError`):**
   ```json
   {
     "timestamp": "2026-12-04T12:00:00Z",
     "status": 400,
     "code": "VALIDATION_ERROR",
     "message": "latitude must be less than or equal to 90.0",
     "path": "/api/incidents",
     "traceId": "9a8b7c6d..."
   }
   ```
   Canonical error codes: `400 VALIDATION_ERROR` / `INVALID_REQUEST` / `BLOOD_BANK_REQUIRED`, `401 UNAUTHENTICATED` / `INVALID_CREDENTIALS` / `INVALID_REFRESH_TOKEN`, `403 ACCESS_DENIED` / `PRESCRIPTION_REQUIRED` / `HOSPITAL_NOT_VERIFIED`, `404 NOT_FOUND`, `409` (`IDEMPOTENCY_KEY_REUSED`, `INVALID_STATUS_TRANSITION`, `MAX_RESPONDERS_ASSIGNED`, `ACTIVE_MISSION`, `INSUFFICIENT_STOCK`, `DONATION_EXPIRED`, `AMBULANCE_UNAVAILABLE`), `413 REQUEST_TOO_LARGE`, `415 UNSUPPORTED_MEDIA_TYPE`, `429 RATE_LIMITED`.
3. **DTO Backward-Compatibility Rule (Mandatory in M1):**
   - Never rename or remove existing paths or existing response JSON property names used by Flutter, Angular, or E2E scripts.
   - All 6 healthcare controllers (`BloodBankController`, `PharmacyController`, `LaboratoryController`, `MedicalProviderController`, `MedicalDeliveryController`, `MedicalHandoverController`) must migrate from returning raw JPA entities to dedicated DTOs while preserving **100%** of existing serialized property names (`id`, `orderStatus`, `bloodGroup`, `unitsRequested`, `resultSummary`, `trackingCode`, `handoverStatus`, `createdAt`, `updatedAt`, etc.) and adding enriched metadata (`medicineName`, `pharmacyName`, `serviceName`, `patientDisplayName`, `clinicianDisclaimer`, etc.).

---

## 2. Live Implemented Phase 3 & Phase 4 Contracts (Preserved)

### 2.1 Emergency SOS, Ambulance, Hospital & Doctor Binding (`P3-02`)
| Method | Path | `@PreAuthorize` | Contract Rules |
|---|---|---|---|
| `POST` | `/api/incidents` | `isAuthenticated()` | Optional `Idempotency-Key` (`1..128` chars) backed by `pg_advisory_xact_lock`; accepts `emergencyType`, `location`, `notes?`, `triage?`; emits `SOS_CREATED` + `VOLUNTEER_MATCHED`. |
| `POST` | `/api/ems/incidents/{incidentId}/assign-ambulance` | `hasAnyRole('EMS','ADMIN')` | `{ ambulanceId*, etaMinutes? }`: locks incident, checks `AVAILABLE` (or already assigned to this incident, else `409 AMBULANCE_UNAVAILABLE`), sets `assigned_ambulance_id`, `eta_to_scene_minutes`, records `ambulance_tracking`, transitions `SEARCHING\|RESPONDER_ASSIGNED\|EMS_ASSIGNED -> AMBULANCE_ASSIGNED`, emits `AMBULANCE_ASSIGNED`. |
| `POST` | `/api/ems/incidents/{incidentId}/select-hospital` | `hasAnyRole('EMS','ADMIN')` | `{ hospitalId*, etaMinutes?, reason? }`: binds verified hospital (`assigned_hospital_id`, `eta_to_hospital_minutes`), emits `HOSPITAL_ASSIGNED`. **M1 Alignment:** Must permit `SEARCHING \| RESPONDER_ASSIGNED` in addition to `EMS_ASSIGNED \| AMBULANCE_ASSIGNED \| IN_TRANSIT \| HOSPITAL_SELECTED`, recording intermediate `EMS_ASSIGNED` -> `HOSPITAL_SELECTED` in `incident_status_history` (preserving `IncidentStatus.allowedNext()`). |
| `POST` | `/api/ems/incidents/{incidentId}/assign-doctor` | `hasAnyRole('EMS','ADMIN','HOSPITAL')` | `{ doctorUserId*, notes? }`: `HOSPITAL` role scoped via `OrganizationAccessGuard.requireVerifiedHospitalId`; sets `assigned_doctor_id`, emits `DOCTOR_ASSIGNED`. |
| `GET` | `/api/hospitals/me/cases` | `hasRole('HOSPITAL')` | Returns incoming/en-route incidents & handovers scoped to caller's verified `hospital_id`. |
| `POST` | `/api/hospitals/me/cases/{incidentId}/acknowledge` | `hasAnyRole('HOSPITAL','ADMIN')` | `{ accepted*, notes? }`: logs acceptance/diversion & emits `INCIDENT_STATUS_CHANGED`. |
| `PATCH` | `/api/hospitals/{hospitalId}/capabilities` | `hasAnyRole('HOSPITAL','EMS','ADMIN')` | `{ erBedsAvailable?, icuBedsAvailable?, specialties[]?, resources[]? }`: `HOSPITAL` scoped via `OrganizationAccessGuard.assertHospitalAccess`. |
| `GET` | `/api/ambulances/{id}/tracking` | `hasAnyRole('EMS','ADMIN','HOSPITAL')` | Returns top 50 `ambulance_tracking` GPS breadcrumbs. |

### 2.2 Street-Level Map Feed & Routing (`P3-03`)
| Method | Path | `@PreAuthorize` | Contract Rules |
|---|---|---|---|
| `GET` | `/api/map/feed` | `isAuthenticated()` | Supports `includeIncidents`, `includeResponders`, `includeHospitals`, `includeAeds`, `includeAmbulances`, `includePharmacies`, `includeBloodBanks`, `includeLaboratories`, `includeProviders`, `includeRoutes`, plus filters (`priority`, `status`, `emergencyType`, `lat`, `lon`, `radiusKm`). Always includes `prototypeDisclaimer` and `roleScope`. |
| `GET` | `/api/map/route` | `isAuthenticated()` | `?fromLat=&fromLon=&toLat=&toLon=&profile=driving`: calls `OsrmRoutingClient` with automatic `HAVERSINE_FALLBACK`. Returns `{ coordinates[][], distanceMeters, estimatedDurationSeconds, providerMode ('OSRM_PUBLIC'\|'HAVERSINE_FALLBACK'), attribution, disclaimer }`. Never invents live traffic or guaranteed ETA. |

### 2.3 Unified Notifications, Push Tokens & Preferences (`P4-01`)
| Method | Path | `@PreAuthorize` | Contract Rules |
|---|---|---|---|
| `GET` | `/api/notifications` | `isAuthenticated()` | `?unreadOnly=false&category=`: returns `NotificationResponse[]` with backward-compatible `id, type, title, body, read, createdAt` plus additive nullable `category, priority, entityType, entityId, actionRoute, payload`. |
| `GET` | `/api/notifications/unread-count` | `isAuthenticated()` | Returns `{ "unreadCount": <long> }`. |
| `POST` | `/api/notifications/read-all` | `isAuthenticated()` | Marks all own unread notifications read; returns `{ "updatedCount": <int> }`. |
| `PATCH` | `/api/notifications/{id}/read` | `isAuthenticated()` | Marks single own notification read. |
| `POST` | `/api/notifications/push-tokens` | `isAuthenticated()` | `{ platform* ('ANDROID'\|'IOS'\|'WEB'), fcmToken*, deviceId?, appVersion? }`. |
| `DELETE` | `/api/notifications/push-tokens/{token}` | `isAuthenticated()` | Deactivates caller's own push token (`204 No Content`). |
| `GET` / `PUT` | `/api/notifications/preferences` | `isAuthenticated()` | Reads/updates `NotificationPreferencesDto { pushEnabled, emergencySoundEnabled, emergencyVibrationEnabled, quietHoursEnabled, quietHoursStart?, quietHoursEnd?, bloodDonationAlertsEnabled, pharmacyAlertsEnabled, labAlertsEnabled }`. |

---

## 3. Phase 7 Healthcare & Admin Verification Contracts (M1 Target)

### 3.1 Blood Bank, Donor Profiles, Offers & Compatibility Matching
| Method | Path | `@PreAuthorize` | Request / Contract Behavior | Emits |
|---|---|---|---|---|
| `GET` / `PUT` | `/api/blood-donors/me` | `isAuthenticated()` | `BloodDonorProfileRequest { @NotBlank reportedBloodGroup, @NotNull available, lastDonationDate?, latitude?, longitude?, @AssertTrue eligibilityDisclaimerAccepted, notes? }`. Always includes clinical eligibility disclaimer. | — |
| `POST` | `/api/blood-donation-offers` | `isAuthenticated()` | `CreateBloodDonationOfferRequest { bloodBankId?, bloodRequestId?, @NotBlank reportedBloodGroup, @Min(1) @Max(2) unitsOffered, appointmentAt? }` -> `201`. | `BLOOD_DONATION_OFFERED` |
| `GET` | `/api/blood-donation-offers/mine` | `isAuthenticated()` | Returns caller's own donation offers. | — |
| `GET` | `/api/blood-donation-offers` | `hasAnyRole('BLOOD_BANK_STAFF','HOSPITAL','ADMIN')` | Optional `?status=&bloodBankId=`; `BLOOD_BANK_STAFF` scoped to owned blood bank(s). | — |
| `PATCH` | `/api/blood-donation-offers/{offerId}/status` | `isAuthenticated()` (`BLOOD_BANK_STAFF`/`ADMIN`, or donor self-cancel) | `UpdateBloodOfferStatusRequest { @NotBlank status, appointmentAt?, staffNotes?, creditInventory? }`. When transitioning to `COMPLETED` with `creditInventory=true`, transactionally increments `blood_inventory`. | `BLOOD_DONATION_CONFIRMED` |
| `PATCH` | `/api/blood-requests/{reqId}/status` *(hardened)* | `hasAnyRole('BLOOD_BANK_STAFF','HOSPITAL','ADMIN')` | Validates `BloodRequest` state machine (`WORKFLOW_STATE_MACHINES.md`). **If `blood_requests.blood_bank_id` is null**, resolves target bank from optional `UpdateStatusRequest.bloodBankId` or caller's owned blood bank and persists `blood_bank_id` (else `400 BLOOD_BANK_REQUIRED`). Atomically decrements `blood_inventory` once via `inventory_deducted` guard when entering `ALLOCATED` or direct `FULFILLED` (`409 INSUFFICIENT_STOCK` if short). | `BLOOD_REQUEST_UPDATED` |
| `GET` | `/api/blood-requests/{reqId}/matching-donors` | `hasAnyRole('BLOOD_BANK_STAFF','HOSPITAL','ADMIN')` | Returns anonymized preliminary ABO/Rh compatibility counts & eligible nearby donor summaries with `preliminaryMatchDisclaimer` (never claims final clinical crossmatch). | — |

### 3.2 Pharmacy Catalog, Rx Verification, Safe Donations & Assistance Allocation
| Method | Path | `@PreAuthorize` | Request / Contract Behavior | Emits |
|---|---|---|---|---|
| `POST` | `/api/medicines` | `hasAnyRole('PHARMACIST','ADMIN')` | `CreateMedicineRequest { @NotBlank name, activeIngredient?, dosageForm?, strength?, category?, manufacturer?, isEmergencySupply, prescriptionRequired }` -> `201`. | — |
| `GET` | `/api/pharmacies/{pharmacyId}/orders` | `hasAnyRole('PHARMACIST','ADMIN')` | Optional `?status=`; enforces `OrganizationAccessGuard.assertPharmacyOwner` unless `ADMIN`. | — |
| `POST` | `/api/pharmacies/orders` *(extended)* | `isAuthenticated()` | Accepts optional `prescriptionReference`. Non-Rx -> `PLACED` (decrements stock). Rx with non-blank `prescriptionReference` -> `RX_PENDING` (does **not** dispense stock). **Rx with null/blank `prescriptionReference` -> `403 PRESCRIPTION_REQUIRED`** (preserving `HealthcareServiceTest` & `T4-SCEN-04`). | `MEDICINE_ORDER_CREATED` |
| `POST` | `/api/pharmacies/orders/{orderId}/verify-prescription` | `hasAnyRole('PHARMACIST','ADMIN')` | `VerifyPrescriptionRequest { @NotNull Boolean approved, @Size(max=500) String reason }`. Enforces pharmacy ownership; transitions `RX_PENDING -> APPROVED` (with atomic stock check/decrement) or `REJECTED`. | `MEDICINE_ORDER_UPDATED` |
| `POST` | `/api/medicine-donations` | `isAuthenticated()` | `CreateMedicineDonationRequest { @NotNull pharmacyId, medicineId?, @NotBlank medicineName, activeIngredient?, dosageForm?, strength?, @Min(1) quantity, batchNumber?, @Future expiryDate*, @AssertTrue sealedPackagingConfirmed*, isPrescriptionMedicine }`. Routes **only** to a verified `pharmacyId` (never P2P). | `MEDICINE_DONATION_OFFERED` |
| `GET` | `/api/medicine-donations/mine` | `isAuthenticated()` | Returns caller's submitted medicine donations. | — |
| `GET` | `/api/medicine-donations` | `hasAnyRole('PHARMACIST','ADMIN')` | Optional `?pharmacyId=&status=`; scoped to owned pharmacy (`quantity`, `allocatedQuantity`). | — |
| `PATCH` | `/api/medicine-donations/{id}/review` | `hasAnyRole('PHARMACIST','ADMIN')` | `ReviewMedicineDonationRequest { @NotBlank status, rejectionReason? }`. Enforces ownership; blocks approval if `expiryDate <= today`, persisting `EXPIRED_BLOCKED`. | `MEDICINE_DONATION_REVIEWED` |
| `POST` | `/api/medicine-assistance-requests` | `isAuthenticated()` | `CreateMedicineAssistanceRequest { pharmacyId?, medicineId?, @NotBlank requestedMedicineName, @Min(1) quantityRequested, prescriptionReference?, justificationNotes? }`. | — |
| `GET` | `/api/medicine-assistance-requests/mine` | `isAuthenticated()` | Returns caller's assistance requests. | — |
| `GET` | `/api/medicine-assistance-requests` | `hasAnyRole('PHARMACIST','ADMIN')` | Optional `?status=`; scoped to owned pharmacy. | — |
| `PATCH` | `/api/medicine-assistance-requests/{id}/allocate` | `hasAnyRole('PHARMACIST','ADMIN')` | `AllocateAssistanceRequest { @NotNull UUID donationId, @NotBlank status, reviewNotes? }`. Locks `medicine_donations` with **`PESSIMISTIC_WRITE`**; enforces `assertPharmacyOwner` (+ `request.pharmacyId` match if set); re-checks `expiryDate > today` (**persisting `EXPIRED_BLOCKED` in an independent `REQUIRES_NEW` transaction before returning `409 DONATION_EXPIRED`**); blocks missing `prescriptionReference` on Rx donations (`403 PRESCRIPTION_REQUIRED`); checks `(quantity - allocatedQuantity) >= quantityRequested`; atomically increments `allocatedQuantity` (marking donation `ALLOCATED` when exhausted). | `MEDICINE_ASSISTANCE_UPDATED` |

### 3.3 Laboratory Catalog, Home Collection & Secure Result Files
| Method | Path | `@PreAuthorize` | Request / Contract Behavior | Emits |
|---|---|---|---|---|
| `PATCH` | `/api/laboratories/{labId}/services/{serviceId}` | `hasAnyRole('LAB_STAFF','ADMIN')` | Enforces `assertLabOwner`; updates `serviceName`, `category`, `turnaroundHours`, `price`, `preparationInstructions`, `available`, `homeCollectionSupported`, `sampleType`. | — |
| `POST` | `/api/lab-appointments` *(extended)* | `isAuthenticated()` | Accepts optional `homeCollection` + `collectionAddress`. Rejects `400` if `homeCollection=true` when service `homeCollectionSupported=false` or `collectionAddress` is blank. | `LAB_APPOINTMENT_CREATED` |
| `PUT` | `/api/lab-appointments/{appId}/result` *(extended)* | `hasAnyRole('LAB_STAFF','DOCTOR','ADMIN')` | Accepts `{ @NotBlank resultSummary, resultMetrics? (Map<String,Object>), resultFileUrl? }`. Enforces `assertLabResultAuthor`; attaches non-diagnostic `clinicianDisclaimer`; transitions from `BOOKED\|CONFIRMED\|SAMPLE_COLLECTED\|IN_PROGRESS -> COMPLETED`. | `LAB_RESULT_AVAILABLE` |
| `POST` | `/api/lab-appointments/{appId}/result-file` | `hasAnyRole('LAB_STAFF','DOCTOR','ADMIN')` | Multipart `file` (`<= 10 MB`, MIME allowlist `application/pdf`, `image/png`, `image/jpeg`). Stores under externalized `smartaid.storage.lab-results-dir` (outside `target/` and `src/`) with UUID-generated filename; sets `resultFileUrl` to `/api/lab-appointments/{appId}/result-file`. | `LAB_RESULT_AVAILABLE` |
| `GET` | `/api/lab-appointments/{appId}/result-file` | `isAuthenticated()` | Enforces patient (`app.userId == actorId`) / owning-lab (`LAB_STAFF`) / assigned-doctor (`DOCTOR`) / `ADMIN` RBAC. Streams stored file with `Content-Disposition: attachment` and `X-Content-Type-Options: nosniff` (clients must send `Authorization: Bearer <jwt>`). | — |

### 3.4 Doctor Profile/Duty, Medical Deliveries & Admin Org Verification
| Method | Path | `@PreAuthorize` | Request / Contract Behavior |
|---|---|---|---|
| `GET` | `/api/medical-providers/me` | `hasRole('DOCTOR')` | Returns authenticated doctor's linked `MedicalProvider` DTO. |
| `PUT` | `/api/medical-providers/me/duty` | `hasRole('DOCTOR')` | `{ onDuty*, telemedicineEnabled? }`: updates own duty/telemedicine flags. |
| `GET` | `/api/doctors/me/cases` | `hasRole('DOCTOR')` | Returns incidents where `assigned_doctor_id = me` + linked handovers. |
| `GET` | `/api/medical-deliveries/track/{trackingCode}` *(hardened)* | `isAuthenticated()` | Enforces `OrganizationAccessGuard.assertDeliveryTrackAccess(auth, order)` (order owner, owning pharmacist, `EMS`, or `ADMIN`). |
| `GET` | `/api/admin/organizations/pending` | `hasRole('ADMIN')` | Lists pending `hospital_partner_requests` and unverified pharmacies, blood banks, labs, and providers. |
| `POST` | `/api/admin/organizations/{orgType}/{id}/verify` | `hasRole('ADMIN')` | `orgType` in `{HOSPITAL_PARTNER, HOSPITAL, PHARMACY, BLOOD_BANK, LABORATORY, PROVIDER}`; `{ approved*, notes?, latitude?, longitude? }`. Approves/links `HospitalPartnerRequest -> hospitals` (`verified=true`, `hospitalId`), or updates `verification_status` / `verified` on target facility. |
