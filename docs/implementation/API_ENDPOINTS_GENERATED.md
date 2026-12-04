# Smart Aid — Verified REST Endpoint Inventory (135 Live + 26 Phase 7 Planned)

**Verification Date:** 2026-12-04  
**Extraction Method:** Directly verified against all `24` `*Controller.java` files under `backend/src/main/java/com/smartaid/platform/**` and `SecurityConfig.java`.  
**Total Live Endpoints:** **135** across **24 controllers** (`121` prior baseline + `14` implemented in `P3-02`, `P3-03`, `P4-01`).  
**Public Endpoints (`SecurityConfig`):** `/api/auth/**`, `/v3/api-docs/**`, `/swagger-ui/**` *(M1 adds `/swagger-ui.html`)*, `/actuator/health`, `/ws/**`.

---

## 1. Live Implemented Endpoints (135 Mappings)

| Module | Controller | Method | Path | `@PreAuthorize` / Access | Handler |
|---|---|---|---|---|---|
| admin | `AdminController` | `GET` | `/api/admin/overview` | `hasRole('ADMIN')` | `getOverview` |
| admin | `AdminController` | `GET` | `/api/admin/users` | `hasRole('ADMIN')` | `listUsers` |
| admin | `AdminController` | `PATCH` | `/api/admin/users/{id}/roles` | `hasRole('ADMIN')` | `updateUserRoles` |
| admin | `AdminController` | `PATCH` | `/api/admin/users/{id}/status` | `hasRole('ADMIN')` | `updateUserStatus` |
| admin | `AdminController` | `GET` | `/api/admin/volunteers` | `hasRole('ADMIN')` | `listVolunteers` |
| admin | `AdminController` | `POST` | `/api/admin/volunteers/{id}/verify` | `hasRole('ADMIN')` | `verifyVolunteer` |
| admin | `AdminController` | `POST` | `/api/admin/hospitals` | `hasRole('ADMIN')` | `createHospital` |
| admin | `AdminController` | `GET` | `/api/admin/audit-logs` | `hasRole('ADMIN')` | `listAuditLogs` |
| analytics | `AnalyticsController` | `GET` | `/api/analytics/dashboard` | `hasAnyRole('EMS', 'ADMIN', 'VOLUNTEER')` | `getDashboard` |
| analytics | `AnalyticsController` | `GET` | `/api/analytics/research/smart-er-comparison` | `hasAnyRole('EMS', 'ADMIN')` | `runComparison` |
| analytics | `AnalyticsController` | `GET` | `/api/analytics/sandbox-status` | `isAuthenticated()` | `sandboxStatus` |
| auth | `AuthController` | `POST` | `/api/auth/register` | Public (`SecurityConfig`) | `register` |
| auth | `AuthController` | `POST` | `/api/auth/login` | Public (`SecurityConfig`) | `login` |
| auth | `AuthController` | `POST` | `/api/auth/refresh` | Public (`SecurityConfig`) | `refresh` |
| auth | `AuthController` | `POST` | `/api/auth/logout` | Public (`SecurityConfig`) | `logout` |
| auth | `HospitalPartnerController` | `GET` | `/api/hospital-partner/me` | `hasRole('HOSPITAL')` | `current` |
| auth | `UserController` | `GET` | `/api/users/me` | `isAuthenticated()` | `me` |
| disaster | `DisasterController` | `GET` | `/api/disaster/status` | `isAuthenticated()` | `status` |
| disaster | `DisasterController` | `GET` | `/api/disaster/overview` | `hasAnyRole('EMS', 'ADMIN', 'VOLUNTEER')` | `overview` |
| disaster | `DisasterController` | `POST` | `/api/disaster/activate` | `hasAnyRole('EMS', 'ADMIN')` | `activate` |
| disaster | `DisasterController` | `POST` | `/api/disaster/deactivate` | `hasAnyRole('EMS', 'ADMIN')` | `deactivate` |
| disaster | `DisasterController` | `PATCH` | `/api/disaster/incidents/{incidentId}/triage` | `hasAnyRole('EMS', 'ADMIN', 'VOLUNTEER')` | `updateTriage` |
| ems | `EmsController` | `GET` | `/api/ems/dashboard` | `hasAnyRole('EMS','ADMIN')` | `dashboard` |
| ems | `EmsController` | `GET` | `/api/ems/incidents/{incidentId}` | `hasAnyRole('EMS','ADMIN')` | `incident` |
| ems | `EmsController` | `POST` | `/api/ems/incidents/{incidentId}/assign` | `hasAnyRole('EMS','ADMIN')` | `assign` |
| ems | `EmsController` | `POST` | `/api/ems/incidents/{incidentId}/assign-responders` | `hasAnyRole('EMS','ADMIN')` | `assignResponders` |
| ems | `EmsController` | `POST` | `/api/ems/incidents/{incidentId}/assign-ambulance` | `hasAnyRole('EMS','ADMIN')` | `assignAmbulance` |
| ems | `EmsController` | `POST` | `/api/ems/incidents/{incidentId}/select-hospital` | `hasAnyRole('EMS','ADMIN')` | `selectHospital` |
| ems | `EmsController` | `POST` | `/api/ems/incidents/{incidentId}/assign-doctor` | `hasAnyRole('EMS','ADMIN','HOSPITAL')` | `assignDoctor` |
| healthcare | `BloodBankController` | `GET` | `/api/blood-banks` | `isAuthenticated()` | `listBloodBanks` |
| healthcare | `BloodBankController` | `GET` | `/api/blood-banks/{bankId}` | `isAuthenticated()` | `getBloodBank` |
| healthcare | `BloodBankController` | `POST` | `/api/blood-banks` | `hasAnyRole('BLOOD_BANK_STAFF', 'ADMIN')` | `createBloodBank` |
| healthcare | `BloodBankController` | `GET` | `/api/blood-banks/inventory` | `isAuthenticated()` | `searchInventory` |
| healthcare | `BloodBankController` | `GET` | `/api/blood-banks/{bankId}/inventory` | `isAuthenticated()` | `getBankInventory` |
| healthcare | `BloodBankController` | `PUT` | `/api/blood-banks/{bankId}/inventory/{bloodGroup}` | `hasAnyRole('BLOOD_BANK_STAFF', 'ADMIN')` | `updateInventory` |
| healthcare | `BloodBankController` | `POST` | `/api/blood-requests` | `isAuthenticated()` | `createBloodRequest` |
| healthcare | `BloodBankController` | `GET` | `/api/blood-requests` | `isAuthenticated()` | `listBloodRequests` |
| healthcare | `BloodBankController` | `GET` | `/api/blood-requests/{reqId}` | `isAuthenticated()` | `getBloodRequest` |
| healthcare | `BloodBankController` | `PATCH` | `/api/blood-requests/{reqId}/status` | `hasAnyRole('BLOOD_BANK_STAFF', 'HOSPITAL', 'ADMIN')` | `updateBloodRequestStatus` |
| healthcare | `LaboratoryController` | `GET` | `/api/laboratories` | `isAuthenticated()` | `listLaboratories` |
| healthcare | `LaboratoryController` | `POST` | `/api/laboratories` | `hasAnyRole('LAB_STAFF', 'ADMIN')` | `createLaboratory` |
| healthcare | `LaboratoryController` | `GET` | `/api/laboratories/{labId}/services` | `isAuthenticated()` | `listServices` |
| healthcare | `LaboratoryController` | `POST` | `/api/laboratories/{labId}/services` | `hasAnyRole('LAB_STAFF', 'ADMIN')` | `createService` |
| healthcare | `LaboratoryController` | `POST` | `/api/lab-appointments` | `isAuthenticated()` | `bookAppointment` |
| healthcare | `LaboratoryController` | `GET` | `/api/lab-appointments` | `hasAnyRole('LAB_STAFF', 'DOCTOR', 'ADMIN')` | `allAppointments` |
| healthcare | `LaboratoryController` | `GET` | `/api/lab-appointments/mine` | `isAuthenticated()` | `myAppointments` |
| healthcare | `LaboratoryController` | `GET` | `/api/lab-appointments/{appId}` | `isAuthenticated()` | `getAppointment` |
| healthcare | `LaboratoryController` | `PATCH` | `/api/lab-appointments/{appId}/status` | `hasAnyRole('LAB_STAFF', 'ADMIN')` | `updateStatus` |
| healthcare | `LaboratoryController` | `PUT` | `/api/lab-appointments/{appId}/result` | `hasAnyRole('LAB_STAFF', 'DOCTOR', 'ADMIN')` | `submitResult` |
| healthcare | `LaboratoryController` | `GET` | `/api/lab-appointments/{appId}/report` | `isAuthenticated()` | `getReport` |
| healthcare | `MedicalDeliveryController` | `GET` | `/api/medical-deliveries` | `hasAnyRole('PHARMACIST', 'ADMIN')` | `listDeliveries` |
| healthcare | `MedicalDeliveryController` | `POST` | `/api/medical-deliveries` | `hasAnyRole('PHARMACIST', 'ADMIN')` | `createDelivery` |
| healthcare | `MedicalDeliveryController` | `GET` | `/api/medical-deliveries/track/{trackingCode}` | `isAuthenticated()` | `track` |
| healthcare | `MedicalDeliveryController` | `PATCH` | `/api/medical-deliveries/{trackingCode}/status` | `hasAnyRole('PHARMACIST', 'ADMIN')` | `updateStatus` |
| healthcare | `MedicalDeliveryController` | `POST` | `/api/medical-deliveries/{trackingCode}/telemetry` | `hasAnyRole('PHARMACIST', 'ADMIN')` | `updateTelemetry` |
| healthcare | `MedicalHandoverController` | `POST` | `/api/handovers` | `hasAnyRole('EMS', 'ADMIN')` | `createHandover` |
| healthcare | `MedicalHandoverController` | `GET` | `/api/handovers/pending` | `hasAnyRole('HOSPITAL', 'EMS', 'DOCTOR', 'ADMIN')` | `pendingHandovers` |
| healthcare | `MedicalHandoverController` | `GET` | `/api/handovers/{handoverId}` | `hasAnyRole('HOSPITAL', 'EMS', 'DOCTOR', 'ADMIN')` | `getHandover` |
| healthcare | `MedicalHandoverController` | `GET` | `/api/handovers/incident/{incidentId}` | `hasAnyRole('HOSPITAL', 'EMS', 'DOCTOR', 'ADMIN')` | `getByIncident` |
| healthcare | `MedicalHandoverController` | `GET` | `/api/incidents/{incidentId}/handover` | `hasAnyRole('HOSPITAL', 'EMS', 'DOCTOR', 'ADMIN')` | `getByIncidentAlias` |
| healthcare | `MedicalHandoverController` | `POST` | `/api/handovers/{handoverId}/acknowledge` | `hasAnyRole('HOSPITAL', 'DOCTOR', 'ADMIN')` | `acknowledge` |
| healthcare | `MedicalProviderController` | `GET` | `/api/medical-providers` | `isAuthenticated()` | `listProviders` |
| healthcare | `MedicalProviderController` | `GET` | `/api/medical-providers/{providerId}` | `isAuthenticated()` | `getProvider` |
| healthcare | `MedicalProviderController` | `POST` | `/api/medical-providers` | `hasAnyRole('DOCTOR', 'ADMIN')` | `createProvider` |
| healthcare | `MedicalProviderController` | `POST` | `/api/provider-appointments` | `isAuthenticated()` | `bookAppointment` |
| healthcare | `MedicalProviderController` | `GET` | `/api/provider-appointments` | `hasAnyRole('DOCTOR', 'ADMIN')` | `allAppointments` |
| healthcare | `MedicalProviderController` | `GET` | `/api/provider-appointments/mine` | `isAuthenticated()` | `myAppointments` |
| healthcare | `MedicalProviderController` | `GET` | `/api/provider-appointments/{appId}` | `isAuthenticated()` | `getAppointment` |
| healthcare | `MedicalProviderController` | `PATCH` | `/api/provider-appointments/{appId}/status` | `hasAnyRole('DOCTOR', 'ADMIN')` | `updateStatus` |
| healthcare | `MedicalProviderController` | `POST` | `/api/provider-appointments/{appId}/cancel` | `isAuthenticated()` | `cancelAppointment` |
| healthcare | `PharmacyController` | `GET` | `/api/pharmacies` | `isAuthenticated()` | `listPharmacies` |
| healthcare | `PharmacyController` | `GET` | `/api/pharmacies/{pharmacyId}` | `isAuthenticated()` | `getPharmacy` |
| healthcare | `PharmacyController` | `POST` | `/api/pharmacies` | `hasAnyRole('ADMIN', 'PHARMACIST')` | `createPharmacy` |
| healthcare | `PharmacyController` | `GET` | `/api/medicines` | `isAuthenticated()` | `listMedicines` |
| healthcare | `PharmacyController` | `GET` | `/api/medicines/search` | `isAuthenticated()` | `searchMedicines` |
| healthcare | `PharmacyController` | `GET` | `/api/pharmacies/{pharmacyId}/inventory` | `isAuthenticated()` | `getInventory` |
| healthcare | `PharmacyController` | `PUT` | `/api/pharmacies/{pharmacyId}/inventory/{medicineId}` | `hasAnyRole('PHARMACIST', 'ADMIN')` | `updateInventory` |
| healthcare | `PharmacyController` | `POST` | `/api/pharmacies/orders` | `isAuthenticated()` | `placeOrder` |
| healthcare | `PharmacyController` | `GET` | `/api/pharmacies/orders/mine` | `isAuthenticated()` | `myOrders` |
| healthcare | `PharmacyController` | `GET` | `/api/pharmacies/orders/pending` | `hasAnyRole('PHARMACIST', 'ADMIN')` | `pendingOrders` |
| healthcare | `PharmacyController` | `GET` | `/api/pharmacies/orders/{orderId}` | `isAuthenticated()` | `getOrder` |
| healthcare | `PharmacyController` | `PATCH` | `/api/pharmacies/orders/{orderId}/status` | `hasAnyRole('PHARMACIST', 'ADMIN')` | `updateOrderStatus` |
| incident | `IncidentController` | `POST` | `/api/incidents` | `isAuthenticated()` | `create` |
| incident | `IncidentController` | `GET` | `/api/incidents/mine` | `isAuthenticated()` | `mine` |
| incident | `IncidentController` | `GET` | `/api/incidents/my` | `isAuthenticated()` | `my` |
| incident | `IncidentController` | `GET` | `/api/incidents/{id}` | `isAuthenticated()` | `detail` |
| incident | `IncidentController` | `PATCH` | `/api/incidents/{id}/status` | `isAuthenticated()` | `changeStatus` |
| incident | `IncidentController` | `POST` | `/api/incidents/{id}/status` | `isAuthenticated()` | `postStatus` |
| incident | `IncidentController` | `POST` | `/api/incidents/{id}/accept` | `hasRole('VOLUNTEER')` | `acceptIncident` |
| map | `MapController` | `GET` | `/api/map/feed` | `isAuthenticated()` | `feed` |
| map | `MapController` | `GET` | `/api/map/route` | `isAuthenticated()` | `route` |
| notification | `NotificationController` | `GET` | `/api/notifications` | `isAuthenticated()` | `list` |
| notification | `NotificationController` | `GET` | `/api/notifications/unread-count` | `isAuthenticated()` | `unreadCount` |
| notification | `NotificationController` | `POST` | `/api/notifications/read-all` | `isAuthenticated()` | `markAllRead` |
| notification | `NotificationController` | `PATCH` | `/api/notifications/{id}/read` | `isAuthenticated()` | `markRead` |
| notification | `NotificationController` | `POST` | `/api/notifications/push-tokens` | `isAuthenticated()` | `registerPushToken` |
| notification | `NotificationController` | `DELETE` | `/api/notifications/push-tokens/{token}` | `isAuthenticated()` | `unregisterPushToken` |
| notification | `NotificationController` | `GET` | `/api/notifications/preferences` | `isAuthenticated()` | `getPreferences` |
| notification | `NotificationController` | `PUT` | `/api/notifications/preferences` | `isAuthenticated()` | `updatePreferences` |
| profile | `ProfileController` | `GET` | `/api/medical-profile` | `isAuthenticated()` | `medical` |
| profile | `ProfileController` | `PUT` | `/api/medical-profile` | `isAuthenticated()` | `updateMedical` |
| profile | `ProfileController` | `GET` | `/api/emergency-contacts` | `isAuthenticated()` | `contacts` |
| profile | `ProfileController` | `POST` | `/api/emergency-contacts` | `isAuthenticated()` | `createContact` |
| profile | `ProfileController` | `PUT` | `/api/emergency-contacts/{id}` | `isAuthenticated()` | `updateContact` |
| profile | `ProfileController` | `DELETE` | `/api/emergency-contacts/{id}` | `isAuthenticated()` | `deleteContact` |
| resource | `AedController` | `GET` | `/api/aed-devices` | `isAuthenticated()` | `listVerified` |
| resource | `AedController` | `GET` | `/api/aed-devices/nearby` | `isAuthenticated()` | `nearby` |
| resource | `AedController` | `POST` | `/api/aed-devices` | `hasAnyRole('ADMIN', 'EMS')` | `create` |
| resource | `AmbulanceController` | `GET` | `/api/ambulances` | `isAuthenticated()` | `listAll` |
| resource | `AmbulanceController` | `GET` | `/api/ambulances/available` | `isAuthenticated()` | `listAvailable` |
| resource | `AmbulanceController` | `GET` | `/api/ambulances/{id}/tracking` | `hasAnyRole('EMS', 'ADMIN', 'HOSPITAL')` | `trackingHistory` |
| resource | `AmbulanceController` | `POST` | `/api/ambulances` | `hasAnyRole('EMS', 'ADMIN')` | `create` |
| resource | `AmbulanceController` | `PATCH` | `/api/ambulances/{id}/status` | `hasAnyRole('EMS', 'ADMIN')` | `updateStatus` |
| smarter | `HospitalController` | `GET` | `/api/hospitals` | `isAuthenticated()` | `verifiedHospitals` |
| smarter | `HospitalController` | `GET` | `/api/hospitals/me/cases` | `hasRole('HOSPITAL')` | `myCases` |
| smarter | `HospitalController` | `POST` | `/api/hospitals/me/cases/{incidentId}/acknowledge` | `hasAnyRole('HOSPITAL','ADMIN')` | `acknowledgeCase` |
| smarter | `HospitalController` | `GET` | `/api/hospitals/{id}` | `isAuthenticated()` | `getHospital` |
| smarter | `HospitalController` | `GET` | `/api/hospitals/recommendation/{incidentId}` | `hasAnyRole('EMS','ADMIN')` | `recommendation` |
| smarter | `HospitalController` | `PATCH` | `/api/hospitals/{hospitalId}/capacity` | `hasAnyRole('HOSPITAL', 'EMS', 'ADMIN')` | `updateCapacity` |
| smarter | `HospitalController` | `PATCH` | `/api/hospitals/{hospitalId}/capabilities` | `hasAnyRole('HOSPITAL', 'EMS', 'ADMIN')` | `updateCapabilities` |
| smarter | `SmartErController` | `GET` | `/api/smart-er/incidents/{incidentId}/recommendations` | `hasAnyRole('EMS','ADMIN')` | `recommendations` |
| smarter | `SmartErController` | `GET` | `/api/smart-er/{incidentId}` | `hasAnyRole('EMS','ADMIN')` | `recommendationsByIncident` |
| training | `TrainingController` | `GET` | `/api/training/courses` | `isAuthenticated()` | `listCourses` |
| training | `TrainingController` | `GET` | `/api/training/courses/{id}` | `isAuthenticated()` | `getCourseDetail` |
| training | `TrainingController` | `POST` | `/api/training/courses/{id}/quiz` | `isAuthenticated()` | `submitQuiz` |
| volunteer | `SmartDispatchController` | `GET` | `/api/smart-dispatch/incidents/{incidentId}/recommendations` | `hasAnyRole('EMS','ADMIN')` | `recommendations` |
| volunteer | `VolunteerController` | `POST` | `/api/volunteers/me/onboarding` | `isAuthenticated()` | `startOnboarding` |
| volunteer | `VolunteerController` | `GET` | `/api/volunteers/me` | `hasRole('VOLUNTEER')` | `profile` |
| volunteer | `VolunteerController` | `PUT` | `/api/volunteers/me/availability` | `hasRole('VOLUNTEER')` | `availability` |
| volunteer | `VolunteerController` | `PUT` | `/api/volunteers/me/location` | `hasRole('VOLUNTEER')` | `location` |
| volunteer | `VolunteerController` | `GET` | `/api/volunteers/dashboard` | `hasRole('VOLUNTEER')` | `dashboard` |
| volunteer | `VolunteerController` | `GET` | `/api/volunteers/incidents/nearby` | `hasRole('VOLUNTEER')` | `nearby` |
| volunteer | `VolunteerController` | `POST` | `/api/volunteers/incidents/{incidentId}/accept` | `hasRole('VOLUNTEER')` | `accept` |
| volunteer | `VolunteerController` | `GET` | `/api/volunteers/missions/active` | `hasRole('VOLUNTEER')` | `activeMission` |
| volunteer | `VolunteerController` | `PATCH` | `/api/volunteers/missions/{missionId}` | `hasRole('VOLUNTEER')` | `updateMission` |

**Live Total:** `135`

---

## 2. Planned Phase 7 Endpoints (M1 Target — 26 New Mappings)

| Domain | Method | Path | Target `@PreAuthorize` |
|---|---|---|---|
| Blood Bank | `GET` | `/api/blood-donors/me` | `isAuthenticated()` |
| Blood Bank | `PUT` | `/api/blood-donors/me` | `isAuthenticated()` |
| Blood Bank | `POST` | `/api/blood-donation-offers` | `isAuthenticated()` |
| Blood Bank | `GET` | `/api/blood-donation-offers/mine` | `isAuthenticated()` |
| Blood Bank | `GET` | `/api/blood-donation-offers` | `hasAnyRole('BLOOD_BANK_STAFF','HOSPITAL','ADMIN')` |
| Blood Bank | `PATCH` | `/api/blood-donation-offers/{offerId}/status` | `isAuthenticated()` (staff/admin or donor self-cancel) |
| Blood Bank | `GET` | `/api/blood-requests/{reqId}/matching-donors` | `hasAnyRole('BLOOD_BANK_STAFF','HOSPITAL','ADMIN')` |
| Pharmacy | `POST` | `/api/medicines` | `hasAnyRole('PHARMACIST','ADMIN')` |
| Pharmacy | `GET` | `/api/pharmacies/{pharmacyId}/orders` | `hasAnyRole('PHARMACIST','ADMIN')` |
| Pharmacy | `POST` | `/api/pharmacies/orders/{orderId}/verify-prescription` | `hasAnyRole('PHARMACIST','ADMIN')` |
| Pharmacy | `POST` | `/api/medicine-donations` | `isAuthenticated()` |
| Pharmacy | `GET` | `/api/medicine-donations/mine` | `isAuthenticated()` |
| Pharmacy | `GET` | `/api/medicine-donations` | `hasAnyRole('PHARMACIST','ADMIN')` |
| Pharmacy | `PATCH` | `/api/medicine-donations/{id}/review` | `hasAnyRole('PHARMACIST','ADMIN')` |
| Pharmacy | `POST` | `/api/medicine-assistance-requests` | `isAuthenticated()` |
| Pharmacy | `GET` | `/api/medicine-assistance-requests/mine` | `isAuthenticated()` |
| Pharmacy | `GET` | `/api/medicine-assistance-requests` | `hasAnyRole('PHARMACIST','ADMIN')` |
| Pharmacy | `PATCH` | `/api/medicine-assistance-requests/{id}/allocate` | `hasAnyRole('PHARMACIST','ADMIN')` |
| Laboratory | `PATCH` | `/api/laboratories/{labId}/services/{serviceId}` | `hasAnyRole('LAB_STAFF','ADMIN')` |
| Laboratory | `POST` | `/api/lab-appointments/{appId}/result-file` | `hasAnyRole('LAB_STAFF','DOCTOR','ADMIN')` |
| Laboratory | `GET` | `/api/lab-appointments/{appId}/result-file` | `isAuthenticated()` (patient / owning lab / assigned doctor / ADMIN) |
| Doctor | `GET` | `/api/medical-providers/me` | `hasRole('DOCTOR')` |
| Doctor | `PUT` | `/api/medical-providers/me/duty` | `hasRole('DOCTOR')` |
| Doctor | `GET` | `/api/doctors/me/cases` | `hasRole('DOCTOR')` |
| Admin | `GET` | `/api/admin/organizations/pending` | `hasRole('ADMIN')` |
| Admin | `POST` | `/api/admin/organizations/{orgType}/{id}/verify` | `hasRole('ADMIN')` |

**Phase 7 Breakdown:** `7` Blood Bank + `11` Pharmacy + `3` Laboratory + `3` Doctor + `2` Admin = `26` new mappings (`GET/PUT /api/blood-donors/me` counted as 2; `POST/GET /api/lab-appointments/{appId}/result-file` counted as 2).  
**Target Post-M1 Total:** `135 + 26 = 161` REST mappings.
