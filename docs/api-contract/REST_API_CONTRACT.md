# Smart Aid — REST API Shared Contract

**Base Path:** `/api` (plus `/actuator/health`, `/actuator/info`, `/v3/api-docs/**`, `/swagger-ui/**`, `/ws`)  
**Content Type:** `application/json; charset=utf-8`  
**Total Verified Existing Endpoints:** **121 REST mappings across 24 Spring Boot controllers**

---

## 1. Global Protocol, Security & Compatibility Rules

1. **Authentication & RBAC:**
   - Public endpoints (`SecurityConfig`): `/api/auth/**`, `/v3/api-docs/**`, `/swagger-ui/**`, `/actuator/health`, `/ws/**`.
   - All other endpoints require `Authorization: Bearer <accessToken>`. `JwtAuthenticationFilter` verifies HMAC-SHA256 signature, expiry, and `users.existsByIdAndEnabledTrue(userId)`.
   - Seeded roles (`ROLE_*`): `USER`, `VOLUNTEER`, `EMS`, `ADMIN`, `HOSPITAL`, `PHARMACIST`, `LAB_STAFF`, `BLOOD_BANK_STAFF`, `DOCTOR`.
   - Rate limiter (`AuthRateLimitFilter`): `10 req/60s` per `(remoteAddr + path + email/tokenPrefix)` and `60 req/60s` per `remoteAddr` on `/api/auth/{login,register,refresh}`. Max body `8 KB` (`413 REQUEST_TOO_LARGE`).
2. **Standard Error Envelope (`GlobalExceptionHandler` -> `ApiError`):**
   ```json
   {
     "timestamp": "2026-12-03T15:30:00Z",
     "status": 400,
     "code": "VALIDATION_ERROR",
     "message": "latitude must be less than or equal to 90.0",
     "path": "/api/incidents",
     "traceId": "9a8b7c6d..."
   }
   ```
   Standard HTTP codes: `400 VALIDATION_ERROR` / `INVALID_REQUEST`, `401 UNAUTHENTICATED` / `INVALID_CREDENTIALS` / `INVALID_REFRESH_TOKEN`, `403 ACCESS_DENIED`, `404 NOT_FOUND`, `409` (`IDEMPOTENCY_KEY_REUSED`, `INVALID_STATUS_TRANSITION`, `MAX_RESPONDERS_ASSIGNED`, `ACTIVE_MISSION`, `INSUFFICIENT_STOCK`), `413 REQUEST_TOO_LARGE`, `415 UNSUPPORTED_MEDIA_TYPE`, `429 RATE_LIMITED`.
3. **Stability & DTO Rule:**
   - **Never rename or remove** existing endpoint paths or existing response JSON property names used by Flutter/Angular. New fields may only be added cleanly.
   - **Phase 7 Mandatory Refactor (`SEC-01`):** The 6 `healthcare` controllers currently serialize JPA entities directly (`Pharmacy`, `Medicine`, `PharmacyInventory`, `MedicineOrder`, `BloodBank`, `BloodInventory`, `BloodRequest`, `Laboratory`, `LabServiceEntity`, `LabAppointment`, `MedicalProvider`, `ProviderAppointment`, `MedicalDelivery`, `MedicalHandover`). Agent 2 **must** replace those wire returns with dedicated DTOs preserving 100% of existing JSON field names while adding enriched metadata (e.g., `medicineName`, `pharmacyName`, `serviceName`, `patientDisplayName`).

---

## 2. Complete Existing Endpoints Inventory (121 Mappings — Preserved)

### 2.1 Auth, Profile & Partner Status (`AuthController`, `UserController`, `HospitalPartnerController` — 6)

| Method | Path | `@PreAuthorize` | Request / Query | Response DTO (Existing Fields) | Status Codes |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `POST` | `/api/auth/register` | Public | `RegisterRequest { email*, displayName*(2..120), password*(12..128), accountType?(CITIZEN\|VOLUNTEER\|HOSPITAL), organizationName?, registrationNumber? }` | `TokenResponse { accessToken, refreshToken, tokenType, expiresInSeconds, user: UserResponse { id, email, displayName, roles[] } }` | `201`, `400`, `409 EMAIL_IN_USE`, `413`, `429` |
| `POST` | `/api/auth/login` | Public | `LoginRequest { email*, password* }` | `TokenResponse` | `200`, `401`, `429` |
| `POST` | `/api/auth/refresh` | Public | `RefreshRequest { refreshToken* }` | `TokenResponse` | `200`, `401`, `429` |
| `POST` | `/api/auth/logout` | Public | `RefreshRequest { refreshToken* }` | `204 No Content` | `204` |
| `GET` | `/api/users/me` | Authenticated | — | `UserResponse { id, email, displayName, roles[] }` | `200`, `404` |
| `GET` | `/api/hospital-partner/me` | `hasRole('HOSPITAL')` | — | `HospitalPartnerStatusResponse { organizationName, registrationNumber, status, submittedAt }` *(Phase 7 adds optional `hospitalId`)* | `200`, `403`, `404` |

### 2.2 Emergency SOS & Incident Lifecycle (`IncidentController` — 7)

| Method | Path | Access Control | Request / Headers | Response DTO | Emitted Events |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `POST` | `/api/incidents` | Authenticated *(add explicit `@PreAuthorize("isAuthenticated()")`)* | Header `Idempotency-Key?` (`1..128` chars); `CreateIncidentRequest { emergencyType*, location* { latitude[-90..90]*, longitude[-180..180]* }, notes?(<=1000), triage? { conscious, breathing, severeBleeding, chestPain, fallOccurred, trafficAccident } }` | `201`: `IncidentResponse { id, emergencyType, source, status, priority, location { latitude, longitude }, notes, createdAt }` | `SOS_CREATED`, `VOLUNTEER_MATCHED`, WS `/topic/ecc/incidents` |
| `GET` | `/api/incidents/mine` | Authenticated (own) | — | `IncidentResponse[]` | — |
| `GET` | `/api/incidents/my` | Authenticated (own; compatibility alias) | — | `IncidentResponse[]` | — |
| `GET` | `/api/incidents/{id}` | Authenticated + Service check (reporter, assigned volunteer, EMS, ADMIN) | — | `IncidentDetailResponse { incident, timeline[] { status, reason, occurredAt }, responders[] { volunteerId, displayName, status, taskType, taskNotes, etaMinutes, assignedAt, updatedAt, latitude?, longitude? } }` | — |
| `PATCH` | `/api/incidents/{id}/status` | Authenticated + Service check (EMS/ADMIN any valid transition; reporter only `CANCELLED` from `NEW`/`SEARCHING`) | `ChangeStatusRequest { status*, reason?(<=500) }` | `IncidentResponse` | `INCIDENT_STATUS_CHANGED` or `SOS_CANCELLED`, WS `/topic/incidents/{id}` + `/topic/ecc/incidents` |
| `POST` | `/api/incidents/{id}/status` | Compatibility alias of `PATCH /{id}/status` | Same | `IncidentResponse` | Same |
| `POST` | `/api/incidents/{id}/accept` | `hasRole('VOLUNTEER')` (compatibility alias) | — | `MissionResponse` | `VOLUNTEER_ACCEPTED` |

### 2.3 EMS Dispatch, Smart Dispatch & Volunteers (`EmsController`, `SmartDispatchController`, `VolunteerController` — 14)

| Method | Path | `@PreAuthorize` | Request | Response DTO | Emitted Events |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `GET` | `/api/ems/dashboard` | `hasAnyRole('EMS','ADMIN')` | — | `DashboardResponse { activeIncidents, criticalIncidents, incidents[] { id, emergencyType, status, priority, location, createdAt } }` | — |
| `GET` | `/api/ems/incidents/{incidentId}` | `hasAnyRole('EMS','ADMIN')` | — | `IncidentDetail { incident, notes, timeline[] { fromStatus, toStatus, reason, createdAt }, responders[] }` | — |
| `POST` | `/api/ems/incidents/{incidentId}/assign` | `hasAnyRole('EMS','ADMIN')` | — | `IncidentDetail` | `EMS_ASSIGNED` |
| `POST` | `/api/ems/incidents/{incidentId}/assign-responders` | `hasAnyRole('EMS','ADMIN')` | `AssignRespondersRequest { responders*(1..3) [{ volunteerId*, taskType?(<=64), taskNotes?(<=500) }] }` | `IncidentDetail` (`409` on busy/unready/max 3) | `VOLUNTEER_ACCEPTED` |
| `GET` | `/api/smart-dispatch/incidents/{incidentId}/recommendations` | `hasAnyRole('EMS','ADMIN')` | — | `DispatchRecommendation[] { responderId, score, etaMinutes, matchingSkills[], reasons[] }` | — |
| `POST` | `/api/volunteers/me/onboarding` | `isAuthenticated()` | — | `VolunteerProfileResponse { verified, available, location?, certificationValid, skills[], dispatchEligible }` | — |
| `GET` | `/api/volunteers/me` | `hasRole('VOLUNTEER')` | — | `VolunteerProfileResponse` | — |
| `PUT` | `/api/volunteers/me/availability` | `hasRole('VOLUNTEER')` | `AvailabilityRequest { available* }` | `VolunteerProfileResponse` | — |
| `PUT` | `/api/volunteers/me/location` | `hasRole('VOLUNTEER')` | `Coordinates { latitude*, longitude* }` | `VolunteerProfileResponse` | — |
| `GET` | `/api/volunteers/dashboard` | `hasRole('VOLUNTEER')` | — | `VolunteerDashboardResponse { profile, activeMission?, nearbyEligibleIncidents }` | — |
| `GET` | `/api/volunteers/incidents/nearby` | `hasRole('VOLUNTEER')` | — | `NearbyIncidentResponse[] { incident { id, emergencyType, priority, location, createdAt }, distanceKm, estimatedEtaMinutes, matchingSkills[] }` | — |
| `POST` | `/api/volunteers/incidents/{incidentId}/accept` | `hasRole('VOLUNTEER')` | — | `MissionResponse { id, status, estimatedEtaMinutes, incident, acceptedAt, arrivedAt, completedAt, taskType, taskNotes }` | `VOLUNTEER_ACCEPTED` |
| `GET` | `/api/volunteers/missions/active` | `hasRole('VOLUNTEER')` | — | `MissionResponse` | — |
| `PATCH` | `/api/volunteers/missions/{missionId}` | `hasRole('VOLUNTEER')` | `UpdateMissionRequest { status* (ARRIVED\|COMPLETED\|CANCELLED) }` | `MissionResponse` | `VOLUNTEER_ARRIVED` / `VOLUNTEER_COMPLETED` |

### 2.4 Hospitals, Smart ER, Fleet, AEDs & Map (`HospitalController`, `SmartErController`, `AedController`, `AmbulanceController`, `MapController` — 14)

| Method | Path | `@PreAuthorize` | Request / Params | Response DTO |
| :--- | :--- | :--- | :--- | :--- |
| `GET` | `/api/hospitals` | Authenticated | — | `HospitalResponse[] { id, name, latitude, longitude, estimatedCongestion, verified, specialties[], resources[], sandboxData, updatedAt }` |
| `GET` | `/api/hospitals/{id}` | Authenticated | — | `HospitalResponse` |
| `GET` | `/api/hospitals/recommendation/{incidentId}` | `hasAnyRole('EMS','ADMIN')` | — | `HospitalRecommendation[]` (alias) |
| `PATCH` | `/api/hospitals/{hospitalId}/capacity` | `hasAnyRole('HOSPITAL','EMS','ADMIN')` | `UpdateCapacityRequest { estimatedCongestion*(0..100), sourceNote? }` *(Phase 7 adds hospital ownership check for `HOSPITAL` role)* | `HospitalCapacityResponse { id, name, estimatedCongestion, updatedAt, sourceNote }` |
| `GET` | `/api/smart-er/incidents/{incidentId}/recommendations` | `hasAnyRole('EMS','ADMIN')` | — | `HospitalRecommendation[] { hospitalId, hospitalName, score, etaMinutes, travelTimeScore, capabilityScore, specialtyScore, congestionScore, reasons[] }` |
| `GET` | `/api/smart-er/{incidentId}` | `hasAnyRole('EMS','ADMIN')` | — | `HospitalRecommendation[]` (alias) |
| `GET` | `/api/aed-devices` | Authenticated | — | `AedResponse[] { id, label, resourceType, latitude, longitude, availabilityStatus, verified, updatedAt, distanceMeters? }` |
| `GET` | `/api/aed-devices/nearby` | Authenticated | `lat, lng, radiusMeters=5000, limit=20` | `AedResponse[]` |
| `POST` | `/api/aed-devices` | `hasAnyRole('ADMIN','EMS')` | `CreateAedRequest { label*, resourceType?, latitude*, longitude*, availabilityStatus? }` | `201`: `AedResponse` |
| `GET` | `/api/ambulances` | `isAuthenticated()` | — | `AmbulanceResponse[] { id, callSign, status, latitude, longitude, updatedAt }` |
| `GET` | `/api/ambulances/available` | `isAuthenticated()` | — | `AmbulanceResponse[]` |
| `POST` | `/api/ambulances` | `hasAnyRole('EMS','ADMIN')` | `CreateAmbulanceRequest { callSign*, status?, latitude?, longitude? }` | `201`: `AmbulanceResponse` |
| `PATCH` | `/api/ambulances/{id}/status` | `hasAnyRole('EMS','ADMIN')` | `UpdateAmbulanceStatusRequest { status*, latitude?, longitude? }` | `AmbulanceResponse` *(Phase 3 writes `ambulance_tracking`)* |
| `GET` | `/api/map/feed` | `isAuthenticated()` | `priority[], status[], emergencyType[], includeIncidents=true, includeResponders=true, includeHospitals=true, includeAeds=false, includeAmbulances=false, lat?, lon?, radiusKm?` | `MapFeedResponse { prototypeDisclaimer, generatedAt, roleScope, incidents[], responders[], hospitals[], aeds[], ambulances[] }` |

### 2.5 Disaster, Admin, Analytics, Notifications, Profile & Training (`DisasterController`, `AdminController`, `AnalyticsController`, `NotificationController`, `ProfileController`, `TrainingController` — 27)

| Module | Method & Path | `@PreAuthorize` | Summary |
| :--- | :--- | :--- | :--- |
| **Disaster (5)** | `GET /api/disaster/status` | Authenticated | Persistent `DisasterStatus { active, disasterType, disasterLevel, affectedArea, activatedAt, activeIncidentsCount, respondersMobilizedCount, sourceType, prototypeDisclaimer }` |
| | `GET /api/disaster/overview` | `hasAnyRole('EMS','ADMIN','VOLUNTEER')` | `DisasterOverview { status, priorityQueue[] (sorted RED->YELLOW->GREEN->BLACK), redCount, yellowCount, greenCount, blackCount }` |
| | `POST /api/disaster/activate` | `hasAnyRole('EMS','ADMIN')` | `ActivateDisasterRequest { disasterType*, disasterLevel*, affectedArea*, centerLat?, centerLng?, radiusKm?, notes? }` -> emits `DISASTER_MODE_ACTIVATED` |
| | `POST /api/disaster/deactivate` | `hasAnyRole('EMS','ADMIN')` | Deactivates disaster mode -> emits `DISASTER_MODE_DEACTIVATED` |
| | `PATCH /api/disaster/incidents/{incidentId}/triage` | `hasAnyRole('EMS','ADMIN','VOLUNTEER')` | `UpdateTriageTagRequest { triageTag*(RED\|YELLOW\|GREEN\|BLACK), notes? }` -> emits `SOS_UPDATED` |
| **Admin (8)** | `GET /api/admin/overview` | `hasRole('ADMIN')` | `SystemOverview { totalUsers, totalVolunteers, pendingVolunteerVerifications, activeIncidents, totalHospitals, totalAmbulances, totalAeds }` |
| | `GET /api/admin/users` | `hasRole('ADMIN')` | `UserSummary[] { id, email, displayName, enabled, roles[], createdAt }` |
| | `PATCH /api/admin/users/{id}/roles` | `hasRole('ADMIN')` | `UpdateUserRolesRequest { roles* }` |
| | `PATCH /api/admin/users/{id}/status` | `hasRole('ADMIN')` | `UpdateUserStatusRequest { enabled }` |
| | `GET /api/admin/volunteers` | `hasRole('ADMIN')` | `VolunteerSummary[]` |
| | `POST /api/admin/volunteers/{id}/verify` | `hasRole('ADMIN')` | Marks volunteer `verified = true` |
| | `POST /api/admin/hospitals` | `hasRole('ADMIN')` | `CreateHospitalRequest` -> `201 HospitalResponse` |
| | `GET /api/admin/audit-logs` | `hasRole('ADMIN')` | `AuditLogEntry[]` |
| **Analytics (3)** | `GET /api/analytics/dashboard` | `hasAnyRole('EMS','ADMIN','VOLUNTEER')` | `DashboardOverview` (DB metrics + transparent `LOCAL_SANDBOX` baseline flag) |
| | `GET /api/analytics/research/smart-er-comparison` | `hasAnyRole('EMS','ADMIN')` | `ResearchReport` (Nearest vs Random(42) vs Smart ER) |
| | `GET /api/analytics/sandbox-status` | `isAuthenticated()` | `SandboxAdapterStatus[]` |
| **Notifications (2)** | `GET /api/notifications` | Authenticated (own) | `NotificationResponse[] { id, type, title, body, read, createdAt }` *(extended in §3)* |
| | `PATCH /api/notifications/{id}/read` | Authenticated (own) | Marks notification read -> `NotificationResponse` |
| **Profile (6)** | `GET/PUT /api/medical-profile` | Authenticated (own) | `MedicalProfileRequest/Response { bloodType, allergies, medications, emergencyNotes, sharingConsent, updatedAt }` |
| | `GET/POST /api/emergency-contacts`, `PUT/DELETE /{id}` | Authenticated (own) | `ContactRequest/Response { id, fullName, relationship, phone, primary }` |
| **Training (3)** | `GET /api/training/courses`, `/{id}`, `POST /{id}/quiz` | Authenticated | Courses, lessons, quiz submission (auto-syncs `BLS` certification on pass) |

### 2.6 Connected Healthcare Existing Endpoints (53 Mappings Across 6 Controllers)

> **Stability & Security Note:** Existing fields in all 53 routes below are preserved; Phase 7 swaps JPA entity return classes for matching DTOs and adds organization ownership validation.

- **Pharmacy (`PharmacyController` — 12):**
  - `GET /api/pharmacies?emergencySuppliesOnly=false` (Authenticated)
  - `GET /api/pharmacies/{pharmacyId}` (Authenticated)
  - `POST /api/pharmacies` (`PHARMACIST`, `ADMIN`)
  - `GET /api/medicines?query=&emergencySuppliesOnly=false` (Authenticated)
  - `GET /api/medicines/search?q=&emergencySuppliesOnly=false` (Authenticated)
  - `GET /api/pharmacies/{pharmacyId}/inventory` (Authenticated)
  - `PUT /api/pharmacies/{pharmacyId}/inventory/{medicineId}` (`PHARMACIST`, `ADMIN`)
  - `POST /api/pharmacies/orders` (`isAuthenticated()`)
  - `GET /api/pharmacies/orders/mine` (`isAuthenticated()`)
  - `GET /api/pharmacies/orders/pending` (`PHARMACIST`, `ADMIN` — Phase 7 scopes to caller's pharmacy unless `ADMIN`)
  - `GET /api/pharmacies/orders/{orderId}` (`isAuthenticated()` + owner/staff check)
  - `PATCH /api/pharmacies/orders/{orderId}/status` (`PHARMACIST`, `ADMIN`)
- **Medical Deliveries (`MedicalDeliveryController` — 5):**
  - `GET /api/medical-deliveries`, `POST /api/medical-deliveries`, `PATCH /{trackingCode}/status`, `POST /{trackingCode}/telemetry` (`PHARMACIST`, `ADMIN`)
  - `GET /api/medical-deliveries/track/{trackingCode}` (`isAuthenticated()` — Phase 7 enforces order owner or `PHARMACIST`/`ADMIN`)
- **Blood Bank (`BloodBankController` — 10):**
  - `GET /api/blood-banks`, `GET /api/blood-banks/{bankId}`, `GET /api/blood-banks/inventory`, `GET /api/blood-banks/{bankId}/inventory` (Authenticated)
  - `POST /api/blood-banks`, `PUT /api/blood-banks/{bankId}/inventory/{bloodGroup}` (`BLOOD_BANK_STAFF`, `ADMIN`)
  - `POST /api/blood-requests` (`isAuthenticated()`), `GET /api/blood-requests`, `GET /api/blood-requests/{reqId}` (`isAuthenticated()`: `BLOOD_BANK_STAFF`, `HOSPITAL`, `EMS`, `ADMIN`, or own `requester_id`)
  - `PATCH /api/blood-requests/{reqId}/status` (`BLOOD_BANK_STAFF`, `HOSPITAL`, `ADMIN` — Phase 7 accepts `PENDING`, `APPROVED`, `ALLOCATED`, `PARTIAL`, `DISPATCHED`, `FULFILLED`, `REJECTED`, `CANCELLED` and atomically decrements `blood_inventory` once using `inventory_deducted` guard when entering `ALLOCATED` or direct `FULFILLED`)
- **Laboratory (`LaboratoryController` — 11):**
  - `GET /api/laboratories`, `GET /api/laboratories/{labId}/services` (Authenticated)
  - `POST /api/laboratories`, `POST /api/laboratories/{labId}/services`, `PATCH /api/lab-appointments/{appId}/status` (`LAB_STAFF`, `ADMIN`)
  - `POST /api/lab-appointments`, `GET /api/lab-appointments/mine`, `GET /api/lab-appointments/{appId}`, `GET /api/lab-appointments/{appId}/report` (`isAuthenticated()` + owner/privileged check)
  - `GET /api/lab-appointments` (`LAB_STAFF`, `DOCTOR`, `ADMIN` — Phase 7 scopes `LAB_STAFF` to own lab)
  - `PUT /api/lab-appointments/{appId}/result` (`LAB_STAFF`, `DOCTOR`, `ADMIN`)
- **Medical Providers (`MedicalProviderController` — 9):**
  - `GET /api/medical-providers?type=`, `GET /api/medical-providers/{providerId}` (Authenticated)
  - `POST /api/medical-providers`, `GET /api/provider-appointments`, `PATCH /api/provider-appointments/{appId}/status` (`DOCTOR`, `ADMIN` — Phase 7 scopes `DOCTOR` to own provider)
  - `POST /api/provider-appointments`, `GET /api/provider-appointments/mine`, `GET /api/provider-appointments/{appId}`, `POST /api/provider-appointments/{appId}/cancel` (`isAuthenticated()`)
- **Medical Handovers (`MedicalHandoverController` — 6):**
  - `POST /api/handovers` (`EMS`, `ADMIN`)
  - `GET /api/handovers/pending`, `GET /api/handovers/{handoverId}`, `GET /api/handovers/incident/{incidentId}`, `GET /api/incidents/{incidentId}/handover` (`HOSPITAL`, `EMS`, `DOCTOR`, `ADMIN`)
  - `POST /api/handovers/{handoverId}/acknowledge` (`HOSPITAL`, `DOCTOR`, `ADMIN`)

---

## 3. Target Additive Endpoints (Phases 3, 4 & 7)

### 3.1 Phase 3 — Incident Assignment, Hospital Cases & Street Routing

| Method | Path | `@PreAuthorize` | Request DTO | Response DTO / Behavior | Emits |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `POST` | `/api/ems/incidents/{incidentId}/assign-ambulance` | `hasAnyRole('EMS','ADMIN')` | `AssignAmbulanceRequest { @NotNull UUID ambulanceId, @Min(1) Integer etaMinutes }` | Verifies ambulance is `AVAILABLE` (or already assigned to this incident; else `409 AMBULANCE_UNAVAILABLE`), updates `incidents.assigned_ambulance_id`, `eta_to_scene_minutes`, transitions to `AMBULANCE_ASSIGNED` if in `SEARCHING\|RESPONDER_ASSIGNED\|EMS_ASSIGNED` (or updates assignment in-place if already `AMBULANCE_ASSIGNED\|IN_TRANSIT\|HOSPITAL_SELECTED`; `409` on terminal/`AT_HOSPITAL`), sets `ambulances.status = 'ASSIGNED'`. Returns `EmsDtos.IncidentDetail`. | `AMBULANCE_ASSIGNED` |
| `POST` | `/api/ems/incidents/{incidentId}/select-hospital` | `hasAnyRole('EMS','ADMIN')` | `SelectHospitalRequest { @NotNull UUID hospitalId, @Min(1) Integer etaMinutes, @Size(max=500) String reason }` | Updates `incidents.assigned_hospital_id`, `eta_to_hospital_minutes`, transitions to `HOSPITAL_SELECTED` if in `EMS_ASSIGNED\|AMBULANCE_ASSIGNED\|IN_TRANSIT` (or updates hospital/ETA if already `HOSPITAL_SELECTED`; `409` from `NEW\|SEARCHING\|RESPONDER_ASSIGNED` or terminal/`AT_HOSPITAL`). Returns `EmsDtos.IncidentDetail`. | `HOSPITAL_ASSIGNED` |
| `POST` | `/api/ems/incidents/{incidentId}/assign-doctor` | `hasAnyRole('EMS','ADMIN','HOSPITAL')` | `AssignDoctorRequest { @NotNull UUID doctorUserId, @Size(max=500) String notes }` | Binds verified `DOCTOR` (`incidents.assigned_doctor_id`). Returns `EmsDtos.IncidentDetail`. | `DOCTOR_ASSIGNED` |
| `GET` | `/api/hospitals/me/cases` | `hasRole('HOSPITAL')` | — | Incoming/en-route incidents & handovers scoped exclusively to the authenticated hospital's `hospital_id`. | — |
| `POST` | `/api/hospitals/me/cases/{incidentId}/acknowledge` | `hasAnyRole('HOSPITAL','ADMIN')` | `HospitalCaseAckRequest { @NotNull Boolean accepted, @Size(max=500) String notes }` | Records hospital ER case acceptance or diversion audit log & timeline note. | `INCIDENT_STATUS_CHANGED` |
| `PATCH` | `/api/hospitals/{hospitalId}/capabilities` | `hasAnyRole('HOSPITAL','EMS','ADMIN')` | `UpdateCapabilitiesRequest { erBedsAvailable?, icuBedsAvailable?, specialties[]?, resources[]? }` | Updates hospital beds, specialties, and resource availability (scoped to own `hospitalId` for `HOSPITAL`). | — |
| `GET` | `/api/map/feed` *(extended)* | `isAuthenticated()` | Adds optional params `includePharmacies=false`, `includeBloodBanks=false`, `includeLaboratories=false`, `includeProviders=false`, `includeRoutes=false` | Adds nullable/default-empty arrays `pharmacies[]`, `bloodBanks[]`, `laboratories[]`, `medicalProviders[]`, `routes[]` while keeping all 5 existing fields untouched. | — |
| `GET` | `/api/map/route` | `isAuthenticated()` | `fromLat*, fromLon*, toLat*, toLon*, profile=driving` | `MapRouteResponse { coordinates[][] ([lat,lon]), distanceMeters, estimatedDurationSeconds, providerMode ('OSRM_PUBLIC'\|'HAVERSINE_FALLBACK'), attribution, disclaimer }` — **never invents live traffic or guaranteed ETA**. | — |

### 3.2 Phase 4 — Unified Notifications, Push Tokens & Preferences

| Method | Path | `@PreAuthorize` | Request DTO | Response DTO |
| :--- | :--- | :--- | :--- | :--- |
| `GET` | `/api/notifications` *(extended)* | `isAuthenticated()` | Optional `?unreadOnly=false&category=` | Extends `NotificationResponse` with additive nullable fields `category`, `priority`, `entityType`, `entityId`, `actionRoute`, `payload` (retaining `id, type, title, body, read, createdAt`; clients must parse new fields optionally for legacy test compatibility). |
| `GET` | `/api/notifications/unread-count` | `isAuthenticated()` | — | `{ "unreadCount": 4 }` |
| `POST` | `/api/notifications/read-all` | `isAuthenticated()` | — | `{ "updatedCount": 4 }` |
| `POST` | `/api/notifications/push-tokens` | `isAuthenticated()` | `RegisterPushTokenRequest { @NotBlank platform ('ANDROID'\|'IOS'\|'WEB'), @NotBlank fcmToken, deviceId?, appVersion? }` | `200`/`201` `{ "registered": true, "platform": "ANDROID" }` |
| `DELETE` | `/api/notifications/push-tokens/{token}` | `isAuthenticated()` | Path `token` | `204 No Content` (deactivates own token on logout) |
| `GET` / `PUT` | `/api/notifications/preferences` | `isAuthenticated()` | `NotificationPreferencesDto { pushEnabled, emergencySoundEnabled, emergencyVibrationEnabled, quietHoursEnabled, quietHoursStart?, quietHoursEnd?, bloodDonationAlertsEnabled, pharmacyAlertsEnabled, labAlertsEnabled }` | `NotificationPreferencesDto` |

### 3.3 Phase 7 — Blood Donation, Pharmacy Rx/Donations, Lab Catalog/Results, Doctor & Admin Verification

#### Blood Donation Workflows
| Method | Path | `@PreAuthorize` | Request / Query | Response / Rules | Emits |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `GET` / `PUT` | `/api/blood-donors/me` | `isAuthenticated()` | `BloodDonorProfileRequest { @NotBlank reportedBloodGroup, @NotNull available, lastDonationDate?, latitude?, longitude?, @AssertTrue eligibilityDisclaimerAccepted, notes? }` | Preliminary donor registration only; always includes clinical eligibility disclaimer. | — |
| `POST` | `/api/blood-donation-offers` | `isAuthenticated()` | `CreateBloodDonationOfferRequest { bloodBankId?, bloodRequestId?, @NotBlank reportedBloodGroup, @Min(1) @Max(2) unitsOffered, appointmentAt? }` | `201 BloodDonationOfferResponse` | `BLOOD_DONATION_OFFERED` |
| `GET` | `/api/blood-donation-offers/mine` | `isAuthenticated()` | — | Own donation offers + status | — |
| `GET` | `/api/blood-donation-offers` | `hasAnyRole('BLOOD_BANK_STAFF','HOSPITAL','ADMIN')` | Optional `?status=&bloodBankId=` | Scoped to own blood bank for `BLOOD_BANK_STAFF` | — |
| `PATCH` | `/api/blood-donation-offers/{offerId}/status` | `hasAnyRole('BLOOD_BANK_STAFF','ADMIN')` + donor self-cancel | `UpdateBloodOfferStatusRequest { @NotBlank status ('SCHEDULED'\|'SCREENING_PENDING'\|'COMPLETED'\|'DEFERRED'\|'CANCELLED'), appointmentAt?, staffNotes?, creditInventory? }` | When `COMPLETED` + `creditInventory=true`, increments `blood_inventory` transactionally. | `BLOOD_DONATION_CONFIRMED` |
| `GET` | `/api/blood-requests/{reqId}/matching-donors` | `hasAnyRole('BLOOD_BANK_STAFF','HOSPITAL','ADMIN')` | — | Returns anonymized preliminary ABO/Rh compatibility counts & eligible nearby donor summaries (`preliminaryMatchDisclaimer`). | — |

#### Pharmacy Catalog, Prescriptions & Safe Medicine Donations
| Method | Path | `@PreAuthorize` | Request / Query | Response / Safety Rules | Emits |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `POST` | `/api/medicines` | `hasAnyRole('PHARMACIST','ADMIN')` | `CreateMedicineRequest { @NotBlank name, activeIngredient?, dosageForm?, strength?, category?, manufacturer?, isEmergencySupply, prescriptionRequired }` | `201 MedicineDto` | — |
| `GET` | `/api/pharmacies/{pharmacyId}/orders` | `hasAnyRole('PHARMACIST','ADMIN')` | Optional `?status=` | Scoped strictly to pharmacist's own `pharmacyId` unless `ADMIN`. | — |
| `POST` | `/api/pharmacies/orders` *(extended)* | `isAuthenticated()` | Adds optional `prescriptionReference` on `CreateMedicineOrderRequest` | Non-Rx orders -> `PLACED` (decrements stock). Rx orders with non-blank `prescriptionReference` -> `RX_PENDING` (does **not** dispense until pharmacist verifies); Rx orders without `prescriptionReference` -> **`403 PRESCRIPTION_REQUIRED`** (preserving existing `HealthcareServiceTest` & `T4-SCEN-04` contract). | `MEDICINE_ORDER_CREATED` |
| `POST` | `/api/pharmacies/orders/{orderId}/verify-prescription` | `hasAnyRole('PHARMACIST','ADMIN')` | `VerifyPrescriptionRequest { @NotNull Boolean approved, @Size(max=500) String reason }` | Transitions `RX_PENDING -> APPROVED` (or `REJECTED`). Atomic stock check/decrement on approval. | `MEDICINE_ORDER_UPDATED` |
| `POST` | `/api/medicine-donations` | `isAuthenticated()` | `CreateMedicineDonationRequest { @NotNull pharmacyId, medicineId?, @NotBlank medicineName, activeIngredient?, dosageForm?, strength?, @Min(1) quantity, batchNumber?, @Future expiryDate*, @AssertTrue sealedPackagingConfirmed*, isPrescriptionMedicine }` | Enforces future `expiryDate` and `sealedPackagingConfirmed = true`; routes **only** to a verified `pharmacyId` (never P2P). | `MEDICINE_DONATION_OFFERED` |
| `GET` | `/api/medicine-donations/mine` | `isAuthenticated()` | — | Donor's submitted medicine donations | — |
| `GET` | `/api/medicine-donations` | `hasAnyRole('PHARMACIST','ADMIN')` | Optional `?pharmacyId=&status=` | Scoped to pharmacist's pharmacy (includes `quantity` and `allocatedQuantity`) | — |
| `PATCH` | `/api/medicine-donations/{id}/review` | `hasAnyRole('PHARMACIST','ADMIN')` | `ReviewMedicineDonationRequest { @NotBlank status ('INSPECTION_SCHEDULED'\|'APPROVED_STOCKED'\|'REJECTED'\|'EXPIRED_BLOCKED'), rejectionReason? }` | Blocks approval if expired as of review date. | `MEDICINE_DONATION_REVIEWED` |
| `POST` | `/api/medicine-assistance-requests` | `isAuthenticated()` | `CreateMedicineAssistanceRequest { pharmacyId?, medicineId?, @NotBlank requestedMedicineName, @Min(1) quantityRequested, prescriptionReference?, justificationNotes? }` | `201 MedicineAssistanceResponse` | — |
| `GET` | `/api/medicine-assistance-requests/mine` | `isAuthenticated()` | — | Own assistance requests | — |
| `GET` | `/api/medicine-assistance-requests` | `hasAnyRole('PHARMACIST','ADMIN')` | Optional `?status=` | Scoped to pharmacist's pharmacy | — |
| `PATCH` | `/api/medicine-assistance-requests/{id}/allocate` | `hasAnyRole('PHARMACIST','ADMIN')` | `AllocateAssistanceRequest { @NotNull UUID donationId, @NotBlank status ('ALLOCATED'\|'READY_FOR_PICKUP'\|'FULFILLED'\|'REJECTED'), reviewNotes? }` | Allocates only from `APPROVED_STOCKED` non-expired `medicine_donations` with `(quantity - allocatedQuantity) >= quantityRequested`; atomically increments `allocatedQuantity` (marking donation `ALLOCATED` when exhausted) and requires Rx verification if prescription medicine. | `MEDICINE_ASSISTANCE_UPDATED` |

#### Laboratory Catalog, Home Collection & Results
| Method | Path | `@PreAuthorize` | Request / Behavior | Emits |
| :--- | :--- | :--- | :--- | :--- |
| `PATCH` | `/api/laboratories/{labId}/services/{serviceId}` | `hasAnyRole('LAB_STAFF','ADMIN')` | Updates `serviceName`, `category`, `turnaroundHours`, `price`, `preparationInstructions`, `available`, `homeCollectionSupported`, `sampleType`. | — |
| `POST` | `/api/lab-appointments` *(extended)* | `isAuthenticated()` | Adds optional `homeCollection`, `collectionAddress` (required if `homeCollection=true` and service supports it). | `LAB_APPOINTMENT_CREATED` |
| `PUT` | `/api/lab-appointments/{appId}/result` *(extended)* | `hasAnyRole('LAB_STAFF','DOCTOR','ADMIN')` | `SubmitLabResultRequest { @NotBlank resultSummary, resultMetrics? (Map<String,Object>), resultFileUrl? }`. Attaches non-diagnostic clinician disclaimer. | `LAB_RESULT_AVAILABLE` |
| `POST` | `/api/lab-appointments/{appId}/result-file` | `hasAnyRole('LAB_STAFF','DOCTOR','ADMIN')` | Multipart PDF/image upload (`<= 10 MB`, MIME allowlist `application/pdf,image/png,image/jpeg`) stored safely and returned as authorized `resultFileUrl`. | `LAB_RESULT_AVAILABLE` |

#### Doctor Profile/Duty & Admin Organization Verification
| Method | Path | `@PreAuthorize` | Request / Behavior |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/medical-providers/me` | `hasRole('DOCTOR')` | Returns own linked `MedicalProvider` profile |
| `PUT` | `/api/medical-providers/me/duty` | `hasRole('DOCTOR')` | `{ "onDuty": true, "telemedicineEnabled": true }` |
| `GET` | `/api/doctors/me/cases` | `hasRole('DOCTOR')` | Returns incidents where `assigned_doctor_id = me` + linked handovers |
| `GET` | `/api/admin/organizations/pending` | `hasRole('ADMIN')` | Lists pending `hospital_partner_requests` and unverified pharmacies, blood banks, labs, providers |
| `POST` | `/api/admin/organizations/{orgType}/{id}/verify` | `hasRole('ADMIN')` | `orgType` in `{HOSPITAL_PARTNER\|HOSPITAL\|PHARMACY\|BLOOD_BANK\|LABORATORY\|PROVIDER}`; `VerifyOrganizationRequest { @NotNull Boolean approved, notes?, latitude?, longitude? }` — approves & links `HospitalPartnerRequest -> hospitals` (`verified=true`), sets `verification_status` (`VERIFIED`\|`DECLINED`) & `verified` boolean on `PHARMACY`/`BLOOD_BANK`/`LABORATORY`, or sets `verified` boolean on `HOSPITAL`/`PROVIDER` |
