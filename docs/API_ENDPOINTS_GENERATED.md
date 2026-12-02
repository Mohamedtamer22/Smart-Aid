# Generated endpoint list

Extracted by a regex script from the controller sources (not from a running OpenAPI endpoint), so a few rows may be missing or mislabeled. "any authenticated user" means no `@PreAuthorize` on the method or class; `SecurityConfig` still makes `/api/auth/**` public.

| Module | Method | Path | Access | Handler |
|---|---|---|---|---|
| admin | GET | `/api/admin/overview` | `hasRole('ADMIN')` | getOverview |
| admin | GET | `/api/admin/users` | `hasRole('ADMIN')` | listUsers |
| admin | PATCH | `/api/admin/users/{id}/roles` | `hasRole('ADMIN')` | updateUserRoles |
| admin | PATCH | `/api/admin/users/{id}/status` | `hasRole('ADMIN')` | updateUserStatus |
| admin | GET | `/api/admin/volunteers` | `hasRole('ADMIN')` | listVolunteers |
| admin | POST | `/api/admin/volunteers/{id}/verify` | `hasRole('ADMIN')` | verifyVolunteer |
| admin | POST | `/api/admin/hospitals` | `hasRole('ADMIN')` | createHospital |
| admin | GET | `/api/admin/audit-logs` | `hasRole('ADMIN')` | listAuditLogs |
| analytics | GET | `/api/analytics/dashboard` | `hasAnyRole('EMS', 'ADMIN', 'VOLUNTEER')` | getDashboard |
| analytics | GET | `/api/analytics/research/smart-er-comparison` | `hasAnyRole('EMS', 'ADMIN')` | runComparison |
| auth | POST | `/api/auth/register` | `any authenticated user` | register |
| auth | POST | `/api/auth/login` | `any authenticated user` | login |
| auth | POST | `/api/auth/refresh` | `any authenticated user` | refresh |
| auth | POST | `/api/auth/logout` | `any authenticated user` | logout |
| auth | GET | `/api/hospital-partner/me` | `hasRole('HOSPITAL')` | current |
| auth | GET | `/api/users/me` | `any authenticated user` | me |
| disaster | GET | `/api/disaster/status` | `any authenticated user` | status |
| disaster | GET | `/api/disaster/overview` | `hasAnyRole('EMS', 'ADMIN', 'VOLUNTEER')` | overview |
| disaster | POST | `/api/disaster/activate` | `hasAnyRole('EMS', 'ADMIN')` | activate |
| disaster | POST | `/api/disaster/deactivate` | `hasAnyRole('EMS', 'ADMIN')` | deactivate |
| disaster | PATCH | `/api/disaster/incidents/{incidentId}/triage` | `hasAnyRole('EMS', 'ADMIN', 'VOLUNTEER')` | updateTriage |
| ems | GET | `/api/ems/dashboard` | `hasAnyRole('EMS','ADMIN')` | dashboard |
| ems | GET | `/api/ems/incidents/{incidentId}` | `hasAnyRole('EMS','ADMIN')` | incident |
| ems | POST | `/api/ems/incidents/{incidentId}/assign` | `hasAnyRole('EMS','ADMIN')` | assign |
| healthcare | GET | `/api/blood-banks` | `any authenticated user` | listBloodBanks |
| healthcare | GET | `/api/blood-banks/{bankId}` | `any authenticated user` | getBloodBank |
| healthcare | POST | `/api/blood-banks` | `hasAnyRole('BLOOD_BANK_STAFF', 'ADMIN')` | createBloodBank |
| healthcare | GET | `/api/blood-banks/inventory` | `any authenticated user` | searchInventory |
| healthcare | GET | `/api/blood-banks/{bankId}/inventory` | `any authenticated user` | getBankInventory |
| healthcare | PUT | `/api/blood-banks/{bankId}/inventory/{bloodGroup}` | `hasAnyRole('BLOOD_BANK_STAFF', 'ADMIN')` | updateInventory |
| healthcare | POST | `/api/blood-requests` | `isAuthenticated()` | createBloodRequest |
| healthcare | GET | `/api/blood-requests` | `isAuthenticated()` | listBloodRequests |
| healthcare | GET | `/api/blood-requests/{reqId}` | `isAuthenticated()` | getBloodRequest |
| healthcare | PATCH | `/api/blood-requests/{reqId}/status` | `hasAnyRole('BLOOD_BANK_STAFF', 'HOSPITAL', 'ADMIN')` | updateBloodRequestStatus |
| healthcare | GET | `/api/laboratories` | `any authenticated user` | listLaboratories |
| healthcare | POST | `/api/laboratories` | `hasAnyRole('LAB_STAFF', 'ADMIN')` | createLaboratory |
| healthcare | GET | `/api/laboratories/{labId}/services` | `any authenticated user` | listServices |
| healthcare | POST | `/api/laboratories/{labId}/services` | `hasAnyRole('LAB_STAFF', 'ADMIN')` | createService |
| healthcare | POST | `/api/lab-appointments` | `isAuthenticated()` | bookAppointment |
| healthcare | GET | `/api/lab-appointments` | `hasAnyRole('LAB_STAFF', 'DOCTOR', 'ADMIN')` | allAppointments |
| healthcare | GET | `/api/lab-appointments/mine` | `isAuthenticated()` | myAppointments |
| healthcare | GET | `/api/lab-appointments/{appId}` | `isAuthenticated()` | getAppointment |
| healthcare | PATCH | `/api/lab-appointments/{appId}/status` | `hasAnyRole('LAB_STAFF', 'ADMIN')` | updateStatus |
| healthcare | PUT | `/api/lab-appointments/{appId}/result` | `hasAnyRole('LAB_STAFF', 'DOCTOR', 'ADMIN')` | submitResult |
| healthcare | GET | `/api/lab-appointments/{appId}/report` | `isAuthenticated()` | getReport |
| healthcare | GET | `/api/medical-deliveries` | `hasAnyRole('PHARMACIST', 'ADMIN')` | listDeliveries |
| healthcare | POST | `/api/medical-deliveries` | `hasAnyRole('PHARMACIST', 'ADMIN')` | createDelivery |
| healthcare | GET | `/api/medical-deliveries/track/{trackingCode}` | `isAuthenticated()` | track |
| healthcare | PATCH | `/api/medical-deliveries/{trackingCode}/status` | `hasAnyRole('PHARMACIST', 'ADMIN')` | updateStatus |
| healthcare | POST | `/api/medical-deliveries/{trackingCode}/telemetry` | `hasAnyRole('PHARMACIST', 'ADMIN')` | updateTelemetry |
| healthcare | POST | `/api/handovers` | `hasAnyRole('EMS', 'ADMIN')` | createHandover |
| healthcare | GET | `/api/handovers/pending` | `hasAnyRole('HOSPITAL', 'EMS', 'DOCTOR', 'ADMIN')` | pendingHandovers |
| healthcare | GET | `/api/handovers/{handoverId}` | `hasAnyRole('HOSPITAL', 'EMS', 'DOCTOR', 'ADMIN')` | getHandover |
| healthcare | GET | `/api/handovers/incident/{incidentId}` | `hasAnyRole('HOSPITAL', 'EMS', 'DOCTOR', 'ADMIN')` | getByIncident |
| healthcare | GET | `/api/incidents/{incidentId}/handover` | `hasAnyRole('HOSPITAL', 'EMS', 'DOCTOR', 'ADMIN')` | getByIncidentAlias |
| healthcare | POST | `/api/handovers/{handoverId}/acknowledge` | `hasAnyRole('HOSPITAL', 'DOCTOR', 'ADMIN')` | acknowledge |
| healthcare | GET | `/api/medical-providers` | `any authenticated user` | listProviders |
| healthcare | GET | `/api/medical-providers/{providerId}` | `any authenticated user` | getProvider |
| healthcare | POST | `/api/medical-providers` | `hasAnyRole('DOCTOR', 'ADMIN')` | createProvider |
| healthcare | POST | `/api/provider-appointments` | `isAuthenticated()` | bookAppointment |
| healthcare | GET | `/api/provider-appointments` | `hasAnyRole('DOCTOR', 'ADMIN')` | allAppointments |
| healthcare | GET | `/api/provider-appointments/mine` | `isAuthenticated()` | myAppointments |
| healthcare | GET | `/api/provider-appointments/{appId}` | `isAuthenticated()` | getAppointment |
| healthcare | PATCH | `/api/provider-appointments/{appId}/status` | `hasAnyRole('DOCTOR', 'ADMIN')` | updateStatus |
| healthcare | POST | `/api/provider-appointments/{appId}/cancel` | `isAuthenticated()` | cancelAppointment |
| healthcare | GET | `/api/pharmacies` | `any authenticated user` | listPharmacies |
| healthcare | GET | `/api/pharmacies/{pharmacyId}` | `any authenticated user` | getPharmacy |
| healthcare | POST | `/api/pharmacies` | `hasAnyRole('ADMIN', 'PHARMACIST')` | createPharmacy |
| healthcare | GET | `/api/medicines` | `any authenticated user` | listMedicines |
| healthcare | GET | `/api/medicines/search` | `any authenticated user` | searchMedicines |
| healthcare | GET | `/api/pharmacies/{pharmacyId}/inventory` | `any authenticated user` | getInventory |
| healthcare | PUT | `/api/pharmacies/{pharmacyId}/inventory/{medicineId}` | `hasAnyRole('PHARMACIST', 'ADMIN')` | updateInventory |
| healthcare | POST | `/api/pharmacies/orders` | `isAuthenticated()` | placeOrder |
| healthcare | GET | `/api/pharmacies/orders/mine` | `isAuthenticated()` | myOrders |
| healthcare | GET | `/api/pharmacies/orders/pending` | `hasAnyRole('PHARMACIST', 'ADMIN')` | pendingOrders |
| healthcare | GET | `/api/pharmacies/orders/{orderId}` | `isAuthenticated()` | getOrder |
| healthcare | PATCH | `/api/pharmacies/orders/{orderId}/status` | `hasAnyRole('PHARMACIST', 'ADMIN')` | updateOrderStatus |
| incident | POST | `/api/incidents` | `any authenticated user` | create |
| incident | GET | `/api/incidents/mine` | `any authenticated user` | mine |
| incident | GET | `/api/incidents/my` | `any authenticated user` | my |
| incident | GET | `/api/incidents/{id}` | `any authenticated user` | detail |
| incident | PATCH | `/api/incidents/{id}/status` | `any authenticated user` | changeStatus |
| incident | POST | `/api/incidents/{id}/status` | `any authenticated user` | postStatus |
| incident | POST | `/api/incidents/{id}/accept` | `any authenticated user` | acceptIncident |
| notification | GET | `/api/notifications` | `any authenticated user` | list |
| notification | PATCH | `/api/notifications/{id}/read` | `any authenticated user` | markRead |
| profile | GET | `/api/medical-profile` | `any authenticated user` | medical |
| profile | PUT | `/api/medical-profile` | `any authenticated user` | updateMedical |
| profile | GET | `/api/emergency-contacts` | `any authenticated user` | contacts |
| profile | POST | `/api/emergency-contacts` | `any authenticated user` | createContact |
| profile | PUT | `/api/emergency-contacts/{id}` | `any authenticated user` | updateContact |
| profile | DELETE | `/api/emergency-contacts/{id}` | `any authenticated user` | deleteContact |
| resource | GET | `/api/aed-devices` | `any authenticated user` | listVerified |
| resource | GET | `/api/aed-devices/nearby` | `any authenticated user` | nearby |
| resource | POST | `/api/aed-devices` | `hasAnyRole('ADMIN', 'EMS')` | create |
| resource | GET | `/api/ambulances` | `isAuthenticated()` | listAll |
| resource | GET | `/api/ambulances/available` | `isAuthenticated()` | listAvailable |
| resource | POST | `/api/ambulances` | `hasAnyRole('EMS', 'ADMIN')` | create |
| resource | PATCH | `/api/ambulances/{id}/status` | `hasAnyRole('EMS', 'ADMIN')` | updateStatus |
| smarter | GET | `/api/hospitals` | `any authenticated user` | verifiedHospitals |
| smarter | GET | `/api/hospitals/recommendation/{incidentId}` | `any authenticated user` | recommendation |
| smarter | PATCH | `/api/hospitals/{hospitalId}/capacity` | `hasAnyRole('HOSPITAL', 'EMS', 'ADMIN')` | updateCapacity |
| smarter | GET | `/api/smart-er/incidents/{incidentId}/recommendations` | `hasAnyRole('EMS','ADMIN')` | recommendations |
| smarter | GET | `/api/smart-er/{incidentId}` | `hasAnyRole('EMS','ADMIN')` | recommendationsByIncident |
| training | GET | `/api/training/courses` | `any authenticated user` | listCourses |
| training | GET | `/api/training/courses/{id}` | `any authenticated user` | getCourseDetail |
| training | POST | `/api/training/courses/{id}/quiz` | `any authenticated user` | submitQuiz |
| volunteer | GET | `/api/smart-dispatch/incidents/{incidentId}/recommendations` | `hasAnyRole('EMS','ADMIN')` | recommendations |
| volunteer | POST | `/api/volunteers/me/onboarding` | `isAuthenticated()` | startOnboarding |
| volunteer | GET | `/api/volunteers/me` | `hasRole('VOLUNTEER')` | profile |
| volunteer | PUT | `/api/volunteers/me/availability` | `hasRole('VOLUNTEER')` | availability |
| volunteer | PUT | `/api/volunteers/me/location` | `hasRole('VOLUNTEER')` | location |
| volunteer | GET | `/api/volunteers/dashboard` | `hasRole('VOLUNTEER')` | dashboard |
| volunteer | GET | `/api/volunteers/incidents/nearby` | `hasRole('VOLUNTEER')` | nearby |
| volunteer | POST | `/api/volunteers/incidents/{incidentId}/accept` | `hasRole('VOLUNTEER')` | accept |
| volunteer | GET | `/api/volunteers/missions/active` | `hasRole('VOLUNTEER')` | activeMission |
| volunteer | PATCH | `/api/volunteers/missions/{missionId}` | `hasRole('VOLUNTEER')` | updateMission |

Total: 117
