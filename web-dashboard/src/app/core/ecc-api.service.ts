import { Injectable } from '@angular/core';
import { HttpClient, HttpHeaders, HttpParams } from '@angular/common/http';
import { AuthService } from './auth.service';
import {
  AdminOverview,
  AdminUserSummary,
  AdminVolunteerSummary,
  AnalyticsOverview,
  AuditLogEntry,
  BloodBankItem,
  BloodDonationOfferItem,
  BloodDonorProfile,
  BloodInventoryItem,
  BloodRequestItem,
  CitizenIncident,
  DisasterOverview,
  DisasterStatus,
  DispatchRecommendation,
  DoctorCasesResponse,
  EmsIncidentDetail,
  HospitalCaseItem,
  HospitalCasesResponse,
  HospitalItem,
  HospitalPartnerStatus,
  LabAppointmentItem,
  LabReportItem,
  LabServiceItem,
  LaboratoryItem,
  MapFeedResponse,
  MapFilterState,
  MapRouteResponse,
  MatchingDonorsResponse,
  MedicalDeliveryItem,
  MedicalHandoverItem,
  MedicalProviderItem,
  MedicineAssistanceItem,
  MedicineDonationItem,
  MedicineItem,
  MedicineOrderItem,
  NearbyIncident,
  NotificationItem,
  NotificationPreferences,
  PendingOrganizationItem,
  PharmacyInventoryItem,
  PharmacyItem,
  ProviderAppointmentItem,
  ResearchReport,
  ResponderAssignmentItem,
  SandboxAdapterStatus,
  SmartErRecommendation,
  VerifyOrganizationResponse,
  VolunteerDashboard,
  VolunteerMission,
  VolunteerProfile,
} from './ecc.models';

@Injectable({ providedIn: 'root' })
export class EccApiService {
  constructor(
    private readonly http: HttpClient,
    private readonly auth: AuthService,
  ) {}

  private url(path: string): string {
    return `${this.auth.apiBase}${path}`;
  }

  // ==================== NOTIFICATIONS ====================
  getNotifications(unreadOnly = false, category?: string) {
    let params = new HttpParams().set('unreadOnly', String(unreadOnly));
    if (category && category.trim()) {
      params = params.set('category', category.trim());
    }
    return this.http.get<NotificationItem[]>(this.url('/api/notifications'), { params });
  }

  getUnreadNotificationCount() {
    return this.http.get<{ unreadCount: number }>(this.url('/api/notifications/unread-count'));
  }

  markNotificationRead(id: string) {
    return this.http.patch<NotificationItem>(this.url(`/api/notifications/${id}/read`), {});
  }

  markAllNotificationsRead() {
    return this.http.post<{ updatedCount: number }>(this.url('/api/notifications/read-all'), {});
  }

  getNotificationPreferences() {
    return this.http.get<NotificationPreferences>(this.url('/api/notifications/preferences'));
  }

  updateNotificationPreferences(prefs: NotificationPreferences) {
    return this.http.put<NotificationPreferences>(this.url('/api/notifications/preferences'), prefs);
  }

  // ==================== ADMIN & ECC OVERVIEW ====================
  getAdminOverview() {
    return this.http.get<AdminOverview & Record<string, unknown>>(this.url('/api/admin/overview'));
  }

  getAdminUsers() {
    return this.http.get<Array<AdminUserSummary & Record<string, unknown>>>(this.url('/api/admin/users'));
  }

  updateUserStatus(userId: string, enabled: boolean) {
    return this.http.patch<AdminUserSummary & Record<string, unknown>>(
      this.url(`/api/admin/users/${userId}/status`),
      { enabled },
    );
  }

  updateUserRoles(userId: string, roles: string[]) {
    return this.http.patch<AdminUserSummary>(this.url(`/api/admin/users/${userId}/roles`), { roles });
  }

  getAdminVolunteers() {
    return this.http.get<Array<AdminVolunteerSummary & Record<string, unknown>>>(
      this.url('/api/admin/volunteers'),
    );
  }

  verifyVolunteer(userId: string) {
    return this.http.post<void>(this.url(`/api/admin/volunteers/${userId}/verify`), {});
  }

  createHospital(payload: {
    name: string;
    latitude: number;
    longitude: number;
    estimatedCongestion?: number;
    specialties?: string[];
    resources?: string[];
  }) {
    return this.http.post<HospitalItem>(this.url('/api/admin/hospitals'), payload);
  }

  getAuditLogs() {
    return this.http.get<Array<AuditLogEntry & Record<string, unknown>>>(this.url('/api/admin/audit-logs'));
  }

  getPendingOrganizations() {
    return this.http.get<PendingOrganizationItem[]>(this.url('/api/admin/organizations/pending'));
  }

  verifyOrganization(
    orgType: string,
    id: string,
    payload: { approved: boolean; notes?: string; latitude?: number; longitude?: number },
  ) {
    return this.http.post<VerifyOrganizationResponse>(
      this.url(`/api/admin/organizations/${encodeURIComponent(orgType)}/${id}/verify`),
      payload,
    );
  }

  // ==================== CITIZEN & VOLUNTEER ====================
  createIncident(
    payload: {
      emergencyType: string;
      location: { latitude: number; longitude: number };
      notes?: string;
      triage?: Record<string, unknown>;
    },
    idempotencyKey?: string,
  ) {
    const headers = idempotencyKey
      ? new HttpHeaders({ 'Idempotency-Key': idempotencyKey })
      : undefined;
    return this.http.post<CitizenIncident>(this.url('/api/incidents'), payload, { headers });
  }

  getMyIncidents() {
    return this.http.get<CitizenIncident[]>(this.url('/api/incidents/mine'));
  }

  getIncidentDetail(id: string) {
    return this.http.get<Record<string, unknown>>(this.url(`/api/incidents/${id}`));
  }

  updateIncidentStatus(id: string, status: string, reason?: string) {
    return this.http.patch<CitizenIncident>(this.url(`/api/incidents/${id}/status`), {
      status,
      ...(reason ? { reason } : {}),
    });
  }

  getVolunteerDashboard() {
    return this.http.get<VolunteerDashboard>(this.url('/api/volunteers/dashboard'));
  }

  getVolunteerProfile() {
    return this.http.get<VolunteerProfile>(this.url('/api/volunteers/me'));
  }

  updateVolunteerAvailability(available: boolean) {
    return this.http.put<VolunteerProfile>(this.url('/api/volunteers/me/availability'), { available });
  }

  updateVolunteerLocation(latitude: number, longitude: number) {
    return this.http.put<VolunteerProfile>(this.url('/api/volunteers/me/location'), {
      latitude,
      longitude,
    });
  }

  getNearbyIncidents() {
    return this.http.get<NearbyIncident[]>(this.url('/api/volunteers/incidents/nearby'));
  }

  acceptVolunteerIncident(incidentId: string) {
    return this.http.post<VolunteerMission>(this.url(`/api/volunteers/incidents/${incidentId}/accept`), {});
  }

  getActiveMission() {
    return this.http.get<VolunteerMission>(this.url('/api/volunteers/missions/active'));
  }

  updateVolunteerMission(missionId: string, status: string) {
    return this.http.patch<VolunteerMission>(this.url(`/api/volunteers/missions/${missionId}`), {
      status,
    });
  }

  // ==================== EMS & SMART ER & DISPATCH ====================
  getEmsDashboard() {
    return this.http.get<Record<string, unknown>>(this.url('/api/ems/dashboard'));
  }

  getEmsIncidentDetail(incidentId: string) {
    return this.http.get<EmsIncidentDetail>(this.url(`/api/ems/incidents/${incidentId}`));
  }

  assignEmsToIncident(incidentId: string) {
    return this.http.post<EmsIncidentDetail & Record<string, unknown>>(
      this.url(`/api/ems/incidents/${incidentId}/assign`),
      {},
    );
  }

  assignEmsResponders(incidentId: string, responders: ResponderAssignmentItem[]) {
    return this.http.post<EmsIncidentDetail>(
      this.url(`/api/ems/incidents/${incidentId}/assign-responders`),
      { responders },
    );
  }

  assignAmbulanceToIncident(incidentId: string, ambulanceId: string, etaMinutes?: number) {
    return this.http.post<EmsIncidentDetail>(
      this.url(`/api/ems/incidents/${incidentId}/assign-ambulance`),
      { ambulanceId, ...(etaMinutes != null ? { etaMinutes } : {}) },
    );
  }

  selectHospitalForIncident(
    incidentId: string,
    hospitalId: string,
    etaMinutes?: number,
    reason?: string,
  ) {
    return this.http.post<EmsIncidentDetail>(
      this.url(`/api/ems/incidents/${incidentId}/select-hospital`),
      {
        hospitalId,
        ...(etaMinutes != null ? { etaMinutes } : {}),
        ...(reason ? { reason } : {}),
      },
    );
  }

  assignDoctorToIncident(incidentId: string, doctorUserId: string, notes?: string) {
    return this.http.post<EmsIncidentDetail>(
      this.url(`/api/ems/incidents/${incidentId}/assign-doctor`),
      { doctorUserId, ...(notes ? { notes } : {}) },
    );
  }

  getSmartDispatchRecommendations(incidentId: string) {
    return this.http.get<DispatchRecommendation[]>(
      this.url(`/api/smart-dispatch/incidents/${incidentId}/recommendations`),
    );
  }

  getSmartErRecommendations(incidentId: string) {
    return this.http.get<SmartErRecommendation[]>(
      this.url(`/api/smart-er/incidents/${incidentId}/recommendations`),
    );
  }

  // ==================== SPATIAL MAP & ROUTING ====================
  getMapFeed(filters: MapFilterState) {
    let params = new HttpParams()
      .set('includeIncidents', String(filters.includeIncidents))
      .set('includeResponders', String(filters.includeResponders))
      .set('includeHospitals', String(filters.includeHospitals))
      .set('includeAeds', String(filters.includeAeds))
      .set('includeAmbulances', String(filters.includeAmbulances));

    if (filters.includePharmacies !== undefined) {
      params = params.set('includePharmacies', String(filters.includePharmacies));
    }
    if (filters.includeBloodBanks !== undefined) {
      params = params.set('includeBloodBanks', String(filters.includeBloodBanks));
    }
    if (filters.includeLaboratories !== undefined) {
      params = params.set('includeLaboratories', String(filters.includeLaboratories));
    }
    if (filters.includeProviders !== undefined) {
      params = params.set('includeProviders', String(filters.includeProviders));
    }
    if (filters.includeRoutes !== undefined) {
      params = params.set('includeRoutes', String(filters.includeRoutes));
    }

    const priority = filters.priority.trim();
    const status = filters.status.trim();
    const emergencyType = filters.emergencyType.trim();

    if (priority) params = params.set('priority', priority);
    if (status) params = params.set('status', status);
    if (emergencyType) params = params.set('emergencyType', emergencyType);

    return this.http.get<MapFeedResponse>(this.url('/api/map/feed'), { params });
  }

  getMapRoute(fromLat: number, fromLon: number, toLat: number, toLon: number, profile = 'driving') {
    const params = new HttpParams()
      .set('fromLat', String(fromLat))
      .set('fromLon', String(fromLon))
      .set('toLat', String(toLat))
      .set('toLon', String(toLon))
      .set('profile', profile);
    return this.http.get<MapRouteResponse>(this.url('/api/map/route'), { params });
  }

  // ==================== DISASTER MODE ====================
  getDisasterStatus() {
    return this.http.get<DisasterStatus>(this.url('/api/disaster/status'));
  }

  getDisasterOverview() {
    return this.http.get<DisasterOverview>(this.url('/api/disaster/overview'));
  }

  activateDisaster(payload: {
    disasterType: string;
    disasterLevel: string;
    affectedArea: string;
    centerLat?: number;
    centerLng?: number;
    radiusKm?: number;
    notes?: string;
  }) {
    return this.http.post<DisasterStatus>(this.url('/api/disaster/activate'), payload);
  }

  deactivateDisaster() {
    return this.http.post<DisasterStatus>(this.url('/api/disaster/deactivate'), {});
  }

  updateIncidentTriageTag(incidentId: string, triageTag: string, notes?: string) {
    return this.http.patch<void>(this.url(`/api/disaster/incidents/${incidentId}/triage`), {
      triageTag,
      ...(notes ? { notes } : {}),
    });
  }

  // ==================== ANALYTICS & SANDBOX ====================
  getAnalyticsDashboard() {
    return this.http.get<AnalyticsOverview>(this.url('/api/analytics/dashboard'));
  }

  getSmartErResearchComparison() {
    return this.http.get<ResearchReport>(
      this.url('/api/analytics/research/smart-er-comparison'),
    );
  }

  getSandboxStatus() {
    return this.http.get<SandboxAdapterStatus[]>(this.url('/api/analytics/sandbox-status'));
  }

  // ==================== HOSPITALS, FLEET & AEDs ====================
  getHospitals() {
    return this.http.get<HospitalItem[]>(this.url('/api/hospitals'));
  }

  getHospitalPartnerStatus() {
    return this.http.get<HospitalPartnerStatus>(this.url('/api/hospital-partner/me'));
  }

  getMyHospitalCases() {
    return this.http.get<HospitalCasesResponse>(this.url('/api/hospitals/me/cases'));
  }

  acknowledgeHospitalCase(incidentId: string, accepted: boolean, notes?: string) {
    return this.http.post<HospitalCaseItem>(
      this.url(`/api/hospitals/me/cases/${incidentId}/acknowledge`),
      { accepted, ...(notes ? { notes } : {}) },
    );
  }

  updateHospitalCapacity(
    hospitalId: string,
    estimatedCongestion: number,
    sourceNote: string,
    erBedsAvailable?: number,
    icuBedsAvailable?: number,
  ) {
    return this.http.patch<Record<string, unknown>>(
      this.url(`/api/hospitals/${hospitalId}/capacity`),
      {
        estimatedCongestion,
        sourceNote,
        ...(erBedsAvailable != null ? { erBedsAvailable } : {}),
        ...(icuBedsAvailable != null ? { icuBedsAvailable } : {}),
      },
    );
  }

  updateHospitalCapabilities(
    hospitalId: string,
    payload: {
      erBedsAvailable?: number;
      icuBedsAvailable?: number;
      totalErBeds?: number;
      totalIcuBeds?: number;
      specialties?: string[];
      resources?: string[];
    },
  ) {
    return this.http.patch<HospitalItem>(
      this.url(`/api/hospitals/${hospitalId}/capabilities`),
      payload,
    );
  }

  getAeds() {
    return this.http.get<Array<Record<string, unknown>>>(this.url('/api/aed-devices'));
  }

  getAmbulances() {
    return this.http.get<Array<Record<string, unknown>>>(this.url('/api/ambulances'));
  }

  createAmbulance(payload: {
    callSign: string;
    status?: string;
    latitude?: number;
    longitude?: number;
  }) {
    return this.http.post<Record<string, unknown>>(this.url('/api/ambulances'), payload);
  }

  updateAmbulanceStatus(id: string, status: string, latitude?: number, longitude?: number) {
    return this.http.patch<Record<string, unknown>>(this.url(`/api/ambulances/${id}/status`), {
      status,
      ...(latitude != null ? { latitude } : {}),
      ...(longitude != null ? { longitude } : {}),
    });
  }

  getAmbulanceTracking(id: string) {
    return this.http.get<Array<Record<string, unknown>>>(this.url(`/api/ambulances/${id}/tracking`));
  }

  // ==================== SMART PHARMACY & MEDICAL DELIVERY (F09 + F13) ====================
  getPharmacies(emergencySuppliesOnly = false) {
    const params = emergencySuppliesOnly
      ? new HttpParams().set('emergencySuppliesOnly', 'true')
      : undefined;
    return this.http.get<Array<PharmacyItem & Record<string, unknown>>>(
      this.url('/api/pharmacies'),
      { params },
    );
  }

  searchMedicines(q?: string, emergencySuppliesOnly = false) {
    let params = new HttpParams().set('emergencySuppliesOnly', String(emergencySuppliesOnly));
    if (q && q.trim()) params = params.set('q', q.trim());
    return this.http.get<MedicineItem[]>(this.url('/api/medicines/search'), { params });
  }

  createMedicine(payload: {
    name: string;
    activeIngredient?: string;
    dosageForm?: string;
    strength?: string;
    category?: string;
    manufacturer?: string;
    isEmergencySupply?: boolean;
    prescriptionRequired?: boolean;
  }) {
    return this.http.post<MedicineItem>(this.url('/api/medicines'), payload);
  }

  getPharmacyInventory(pharmacyId: string) {
    return this.http.get<PharmacyInventoryItem[]>(
      this.url(`/api/pharmacies/${pharmacyId}/inventory`),
    );
  }

  updatePharmacyInventory(
    pharmacyId: string,
    medicineId: string,
    stockQuantity: number,
    unitPrice?: number,
  ) {
    return this.http.put<Record<string, unknown>>(
      this.url(`/api/pharmacies/${pharmacyId}/inventory/${medicineId}`),
      { stockQuantity, ...(unitPrice != null ? { unitPrice } : {}) },
    );
  }

  placeMedicineOrder(payload: {
    pharmacyId: string;
    medicineId: string;
    quantity: number;
    deliveryRequested?: boolean;
    deliveryAddress?: string;
    prescriptionReference?: string;
  }) {
    return this.http.post<MedicineOrderItem>(this.url('/api/pharmacies/orders'), payload);
  }

  getMyMedicineOrders() {
    return this.http.get<MedicineOrderItem[]>(this.url('/api/pharmacies/orders/mine'));
  }

  getPendingMedicineOrders() {
    return this.http.get<Array<MedicineOrderItem & Record<string, unknown>>>(
      this.url('/api/pharmacies/orders/pending'),
    );
  }

  getPharmacyOrders(pharmacyId: string, status?: string) {
    const params = status ? new HttpParams().set('status', status) : undefined;
    return this.http.get<MedicineOrderItem[]>(
      this.url(`/api/pharmacies/${pharmacyId}/orders`),
      { params },
    );
  }

  updateMedicineOrderStatus(orderId: string, status: string, note?: string) {
    return this.http.patch<MedicineOrderItem & Record<string, unknown>>(
      this.url(`/api/pharmacies/orders/${orderId}/status`),
      { status, ...(note ? { note } : {}) },
    );
  }

  verifyPrescription(orderId: string, approved: boolean, reason?: string) {
    return this.http.post<MedicineOrderItem>(
      this.url(`/api/pharmacies/orders/${orderId}/verify-prescription`),
      { approved, ...(reason ? { reason } : {}) },
    );
  }

  getDeliveries() {
    return this.http.get<Array<MedicalDeliveryItem & Record<string, unknown>>>(
      this.url('/api/medical-deliveries'),
    );
  }

  createDelivery(payload: {
    orderId: string;
    courierName?: string;
    courierPhone?: string;
    etaMinutes?: number;
    pickupAddress?: string;
    deliveryAddress?: string;
  }) {
    return this.http.post<MedicalDeliveryItem>(this.url('/api/medical-deliveries'), payload);
  }

  trackDelivery(trackingCode: string) {
    return this.http.get<MedicalDeliveryItem>(
      this.url(`/api/medical-deliveries/track/${encodeURIComponent(trackingCode)}`),
    );
  }

  updateDeliveryStatus(trackingCode: string, status: string) {
    return this.http.patch<MedicalDeliveryItem & Record<string, unknown>>(
      this.url(`/api/medical-deliveries/${encodeURIComponent(trackingCode)}/status`),
      { status },
    );
  }

  submitMedicineDonation(payload: {
    pharmacyId: string;
    medicineId?: string;
    medicineName: string;
    activeIngredient?: string;
    dosageForm?: string;
    strength?: string;
    quantity: number;
    batchNumber?: string;
    expiryDate: string;
    sealedPackagingConfirmed: boolean;
    isPrescriptionMedicine: boolean;
  }) {
    return this.http.post<MedicineDonationItem>(this.url('/api/medicine-donations'), payload);
  }

  getMyMedicineDonations() {
    return this.http.get<MedicineDonationItem[]>(this.url('/api/medicine-donations/mine'));
  }

  getMedicineDonations(pharmacyId?: string, status?: string) {
    let params = new HttpParams();
    if (pharmacyId) params = params.set('pharmacyId', pharmacyId);
    if (status) params = params.set('status', status);
    return this.http.get<MedicineDonationItem[]>(this.url('/api/medicine-donations'), { params });
  }

  reviewMedicineDonation(id: string, status: string, rejectionReason?: string) {
    return this.http.patch<MedicineDonationItem>(
      this.url(`/api/medicine-donations/${id}/review`),
      { status, ...(rejectionReason ? { rejectionReason } : {}) },
    );
  }

  createAssistanceRequest(payload: {
    pharmacyId?: string;
    medicineId?: string;
    requestedMedicineName: string;
    quantityRequested: number;
    prescriptionReference?: string;
    justificationNotes?: string;
  }) {
    return this.http.post<MedicineAssistanceItem>(
      this.url('/api/medicine-assistance-requests'),
      payload,
    );
  }

  getMyAssistanceRequests() {
    return this.http.get<MedicineAssistanceItem[]>(
      this.url('/api/medicine-assistance-requests/mine'),
    );
  }

  getAssistanceRequests(status?: string) {
    const params = status ? new HttpParams().set('status', status) : undefined;
    return this.http.get<MedicineAssistanceItem[]>(
      this.url('/api/medicine-assistance-requests'),
      { params },
    );
  }

  allocateAssistanceRequest(
    id: string,
    payload: { donationId?: string; status: string; reviewNotes?: string },
  ) {
    return this.http.patch<MedicineAssistanceItem>(
      this.url(`/api/medicine-assistance-requests/${id}/allocate`),
      payload,
    );
  }

  // ==================== SMART BLOOD BANK (F11) ====================
  getBloodBanks() {
    return this.http.get<Array<BloodBankItem & Record<string, unknown>>>(
      this.url('/api/blood-banks'),
    );
  }

  getBloodInventory() {
    return this.http.get<Array<BloodInventoryItem & Record<string, unknown>>>(
      this.url('/api/blood-banks/inventory'),
    );
  }

  updateBloodInventory(bankId: string, bloodGroup: string, unitsAvailable: number) {
    return this.http.put<BloodInventoryItem & Record<string, unknown>>(
      this.url(`/api/blood-banks/${bankId}/inventory/${encodeURIComponent(bloodGroup)}`),
      { unitsAvailable },
    );
  }

  createBloodRequest(payload: {
    bloodBankId?: string;
    incidentId?: string;
    bloodGroup: string;
    unitsRequested: number;
    urgency?: string;
  }) {
    return this.http.post<BloodRequestItem>(this.url('/api/blood-requests'), payload);
  }

  getBloodRequests() {
    return this.http.get<Array<BloodRequestItem & Record<string, unknown>>>(
      this.url('/api/blood-requests'),
    );
  }

  updateBloodRequestStatus(
    requestId: string,
    status: string,
    note?: string,
    bloodBankId?: string,
  ) {
    return this.http.patch<BloodRequestItem & Record<string, unknown>>(
      this.url(`/api/blood-requests/${requestId}/status`),
      {
        status,
        ...(note ? { note } : {}),
        ...(bloodBankId ? { bloodBankId } : {}),
      },
    );
  }

  getMatchingDonors(requestId: string) {
    return this.http.get<MatchingDonorsResponse>(
      this.url(`/api/blood-requests/${requestId}/matching-donors`),
    );
  }

  getMyDonorProfile() {
    return this.http.get<BloodDonorProfile>(this.url('/api/blood-donors/me'));
  }

  upsertMyDonorProfile(payload: {
    reportedBloodGroup: string;
    available: boolean;
    lastDonationDate?: string;
    latitude?: number;
    longitude?: number;
    eligibilityDisclaimerAccepted: boolean;
    notes?: string;
  }) {
    return this.http.put<BloodDonorProfile>(this.url('/api/blood-donors/me'), payload);
  }

  createBloodDonationOffer(payload: {
    bloodBankId?: string;
    bloodRequestId?: string;
    reportedBloodGroup: string;
    unitsOffered: number;
    appointmentAt?: string;
  }) {
    return this.http.post<BloodDonationOfferItem>(this.url('/api/blood-donation-offers'), payload);
  }

  getMyBloodDonationOffers() {
    return this.http.get<BloodDonationOfferItem[]>(this.url('/api/blood-donation-offers/mine'));
  }

  getBloodDonationOffers(status?: string, bloodBankId?: string) {
    let params = new HttpParams();
    if (status) params = params.set('status', status);
    if (bloodBankId) params = params.set('bloodBankId', bloodBankId);
    return this.http.get<BloodDonationOfferItem[]>(this.url('/api/blood-donation-offers'), {
      params,
    });
  }

  updateBloodDonationOfferStatus(
    offerId: string,
    payload: {
      status: string;
      appointmentAt?: string;
      staffNotes?: string;
      creditInventory?: boolean;
    },
  ) {
    return this.http.patch<BloodDonationOfferItem>(
      this.url(`/api/blood-donation-offers/${offerId}/status`),
      payload,
    );
  }

  // ==================== SMART LAB & MEDICAL PROVIDERS (F10 + F12) ====================
  getLaboratories() {
    return this.http.get<Array<LaboratoryItem & Record<string, unknown>>>(
      this.url('/api/laboratories'),
    );
  }

  getLabServices(labId: string) {
    return this.http.get<LabServiceItem[]>(this.url(`/api/laboratories/${labId}/services`));
  }

  createLabService(
    labId: string,
    payload: {
      serviceName: string;
      category?: string;
      turnaroundHours?: number;
      price?: number;
      preparationInstructions?: string;
      available?: boolean;
      homeCollectionSupported?: boolean;
      sampleType?: string;
    },
  ) {
    return this.http.post<LabServiceItem>(
      this.url(`/api/laboratories/${labId}/services`),
      payload,
    );
  }

  updateLabService(
    labId: string,
    serviceId: string,
    payload: Partial<{
      serviceName: string;
      category: string;
      turnaroundHours: number;
      price: number;
      preparationInstructions: string;
      available: boolean;
      homeCollectionSupported: boolean;
      sampleType: string;
    }>,
  ) {
    return this.http.patch<LabServiceItem>(
      this.url(`/api/laboratories/${labId}/services/${serviceId}`),
      payload,
    );
  }

  bookLabAppointment(payload: {
    laboratoryId: string;
    labServiceId: string;
    scheduledAt?: string;
    homeCollection?: boolean;
    collectionAddress?: string;
  }) {
    return this.http.post<LabAppointmentItem>(this.url('/api/lab-appointments'), payload);
  }

  getAllLabAppointments() {
    return this.http.get<Array<LabAppointmentItem & Record<string, unknown>>>(
      this.url('/api/lab-appointments'),
    );
  }

  getMyLabAppointments() {
    return this.http.get<LabAppointmentItem[]>(this.url('/api/lab-appointments/mine'));
  }

  updateLabAppointmentStatus(appId: string, status: string) {
    return this.http.patch<LabAppointmentItem>(
      this.url(`/api/lab-appointments/${appId}/status`),
      { status },
    );
  }

  publishLabResult(
    appId: string,
    resultSummary: string,
    resultMetrics?: Record<string, unknown>,
    resultFileUrl?: string,
  ) {
    return this.http.put<LabAppointmentItem & Record<string, unknown>>(
      this.url(`/api/lab-appointments/${appId}/result`),
      {
        resultSummary,
        ...(resultMetrics ? { resultMetrics } : {}),
        ...(resultFileUrl ? { resultFileUrl } : {}),
      },
    );
  }

  uploadLabResultFile(appId: string, file: File) {
    const form = new FormData();
    form.append('file', file);
    return this.http.post<LabAppointmentItem>(
      this.url(`/api/lab-appointments/${appId}/result-file`),
      form,
    );
  }

  downloadLabResultFile(appId: string) {
    return this.http.get(this.url(`/api/lab-appointments/${appId}/result-file`), {
      responseType: 'blob',
    });
  }

  getLabReport(appId: string) {
    return this.http.get<LabReportItem>(this.url(`/api/lab-appointments/${appId}/report`));
  }

  // Doctors / Medical Providers
  getMedicalProviders(type?: string) {
    const params = type ? new HttpParams().set('type', type) : undefined;
    return this.http.get<Array<MedicalProviderItem & Record<string, unknown>>>(
      this.url('/api/medical-providers'),
      { params },
    );
  }

  getMyDoctorProfile() {
    return this.http.get<MedicalProviderItem>(this.url('/api/medical-providers/me'));
  }

  updateMyDoctorDuty(onDuty: boolean, telemedicineEnabled?: boolean) {
    return this.http.put<MedicalProviderItem>(this.url('/api/medical-providers/me/duty'), {
      onDuty,
      ...(telemedicineEnabled !== undefined ? { telemedicineEnabled } : {}),
    });
  }

  getMyDoctorCases() {
    return this.http.get<DoctorCasesResponse>(this.url('/api/doctors/me/cases'));
  }

  bookProviderAppointment(payload: {
    providerId: string;
    scheduledAt?: string;
    appointmentType?: string;
    chiefComplaint?: string;
  }) {
    return this.http.post<ProviderAppointmentItem>(
      this.url('/api/provider-appointments'),
      payload,
    );
  }

  getAllProviderAppointments() {
    return this.http.get<Array<ProviderAppointmentItem & Record<string, unknown>>>(
      this.url('/api/provider-appointments'),
    );
  }

  getMyProviderAppointments() {
    return this.http.get<ProviderAppointmentItem[]>(
      this.url('/api/provider-appointments/mine'),
    );
  }

  updateProviderAppointmentStatus(appId: string, status: string) {
    return this.http.patch<ProviderAppointmentItem & Record<string, unknown>>(
      this.url(`/api/provider-appointments/${appId}/status`),
      { status },
    );
  }

  cancelProviderAppointment(appId: string) {
    return this.http.post<ProviderAppointmentItem>(
      this.url(`/api/provider-appointments/${appId}/cancel`),
      {},
    );
  }

  // ==================== MEDICAL HANDOVERS (F15) ====================
  createHandover(payload: {
    incidentId: string;
    receivingHospitalId: string;
    triageSummary?: string;
    vitalSigns?: string;
    interventionsAdministered?: string;
    allergyAlerts?: string;
    medicationNotes?: string;
  }) {
    return this.http.post<MedicalHandoverItem>(this.url('/api/handovers'), payload);
  }

  getPendingHandovers() {
    return this.http.get<Array<MedicalHandoverItem & Record<string, unknown>>>(
      this.url('/api/handovers/pending'),
    );
  }

  getHandoverByIncident(incidentId: string) {
    return this.http.get<MedicalHandoverItem>(
      this.url(`/api/handovers/incident/${incidentId}`),
    );
  }

  acknowledgeHandover(handoverId: string, receivingStaffName: string) {
    return this.http.post<MedicalHandoverItem & Record<string, unknown>>(
      this.url(`/api/handovers/${handoverId}/acknowledge`),
      { receivingStaffName },
    );
  }
}
