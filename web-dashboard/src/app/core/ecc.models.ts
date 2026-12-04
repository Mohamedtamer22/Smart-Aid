export interface ApiErrorPayload {
  timestamp?: string;
  status?: number;
  code?: string;
  message?: string;
  path?: string;
  traceId?: string;
}

export interface HospitalItem {
  id: string;
  name: string;
  latitude: number;
  longitude: number;
  estimatedCongestion: number | null;
  verified: boolean;
  specialties: string[];
  resources: string[];
  sandboxData: boolean;
  updatedAt: string;
  erBedsAvailable?: number | null;
  icuBedsAvailable?: number | null;
  totalErBeds?: number | null;
  totalIcuBeds?: number | null;
}

export interface HospitalCaseItem {
  incidentId: string;
  emergencyType: string;
  status: string;
  priority: string;
  triageTag: string | null;
  latitude: number;
  longitude: number;
  assignedAmbulanceId: string | null;
  ambulanceCallSign: string | null;
  assignedDoctorId: string | null;
  assignedDoctorName: string | null;
  etaToHospitalMinutes: number | null;
  createdAt: string;
  handoverId: string | null;
  handoverStatus: string | null;
  triageSummary: string | null;
  handoverTransferredAt: string | null;
}

export interface HospitalCasesResponse {
  hospitalId: string;
  hospitalName: string;
  cases: HospitalCaseItem[];
}

export interface HospitalPartnerStatus {
  organizationName: string;
  registrationNumber: string;
  status: string;
  submittedAt: string;
  hospitalId: string | null;
}

export interface SandboxAdapterStatus {
  adapterKey: string;
  adapterName: string;
  mode: string;
  simulated: boolean;
  badge: string;
  disclaimer: string;
}

export interface AnalyticsOverview {
  totalIncidents: number;
  activeIncidents: number;
  resolvedIncidents: number;
  averageResponseTimeMinutes: number;
  volunteerAcceptanceRatePercent: number;
  incidentsByType: Record<string, number>;
  incidentsByPriority: Record<string, number>;
  totalHospitals: number;
  totalAeds: number;
  availableAmbulances: number;
  demoBaseline: boolean;
  dataSource: string;
  disclaimer: string;
  adapters: SandboxAdapterStatus[];
}

export interface StrategyEvaluation {
  strategyName: string;
  hospitalName: string;
  travelTimeEtaMinutes: number;
  hasSpecialty: boolean;
  hasResource: boolean;
  congestionLevel: number;
  compositeScore: number;
  explanation: string;
}

export interface ResearchComparison {
  incidentId: string;
  emergencyType: string;
  patientLatitude: number;
  patientLongitude: number;
  nearestHospital: StrategyEvaluation;
  randomHospital: StrategyEvaluation;
  smartErRecommendation: StrategyEvaluation;
  conclusion: string;
}

export interface ResearchReport {
  benchmarks: ResearchComparison[];
  nearestAverageScore: number;
  randomAverageScore: number;
  smartErAverageScore: number;
  summaryNotes: string;
  demoBaseline: boolean;
  dataSource: string;
  disclaimer: string;
}

export interface DispatchRecommendation {
  responderId: string;
  score: number;
  etaMinutes: number;
  matchingSkills: string[];
  reasons: string[];
}

export interface SmartErRecommendation {
  hospitalId: string;
  hospitalName: string;
  score: number;
  etaMinutes: number;
  travelTimeScore: number;
  capabilityScore: number;
  specialtyScore: number;
  congestionScore: number;
  reasons: string[];
}

export interface IncidentLocation {
  latitude: number;
  longitude: number;
}

export interface EmsIncidentSummary {
  id: string;
  emergencyType: string;
  status: string;
  priority: string;
  location: IncidentLocation;
  createdAt: string;
  triageTag?: string | null;
  assignedHospitalId?: string | null;
  assignedAmbulanceId?: string | null;
  assignedDoctorId?: string | null;
  etaToSceneMinutes?: number | null;
  etaToHospitalMinutes?: number | null;
}

export interface EmsTimelineEvent {
  fromStatus: string | null;
  toStatus: string;
  reason: string | null;
  createdAt: string;
}

export interface IncidentResponderSummary {
  volunteerId: string;
  displayName: string;
  status: string;
  taskType: string | null;
  taskNotes: string | null;
  etaMinutes: number | null;
  assignedAt: string | null;
  updatedAt: string | null;
  latitude: number | null;
  longitude: number | null;
}

export interface EmsIncidentDetail {
  incident: EmsIncidentSummary;
  notes: string | null;
  timeline: EmsTimelineEvent[];
  responders: IncidentResponderSummary[];
}

export interface EmsDashboardResponse {
  activeIncidents: number;
  criticalIncidents: number;
  incidents: EmsIncidentSummary[];
}

export interface ResponderAssignmentItem {
  volunteerId: string;
  taskType?: string;
  taskNotes?: string;
}

export interface CitizenIncident {
  id: string;
  emergencyType: string;
  source: string;
  status: string;
  priority: string;
  location: IncidentLocation;
  notes: string | null;
  createdAt: string;
  triageTag?: string | null;
  assignedHospitalId?: string | null;
  assignedAmbulanceId?: string | null;
  assignedDoctorId?: string | null;
  etaToSceneMinutes?: number | null;
  etaToHospitalMinutes?: number | null;
}

export interface MapIncidentMarker {
  id: string;
  emergencyType: string;
  priority: string;
  status: string;
  latitude: number;
  longitude: number;
  createdAt: string;
  assignedResponderCount: number;
  triagePriority: string;
  notesSummary: string | null;
}

export interface MapResponderMarker {
  volunteerId: string;
  displayName: string;
  latitude: number | null;
  longitude: number | null;
  available: boolean;
  activeMissionId: string | null;
  taskType: string | null;
  distanceKm: number | null;
  skills: string[];
}

export interface AedMarker {
  id: string;
  label: string;
  resourceType: string;
  latitude: number;
  longitude: number;
  availabilityStatus: string;
  verified: boolean;
  updatedAt: string;
  distanceMeters: number | null;
}

export interface AmbulanceMarker {
  id: string;
  callSign: string;
  status: string;
  latitude: number | null;
  longitude: number | null;
  updatedAt: string;
}

export interface MapPharmacyMarker {
  id: string;
  name: string;
  address: string;
  latitude: number;
  longitude: number;
  phone: string | null;
  openingHours: string | null;
  emergencySuppliesAvailable: boolean;
  distanceKm: number | null;
}

export interface MapBloodBankMarker {
  id: string;
  name: string;
  address: string;
  latitude: number;
  longitude: number;
  phone: string | null;
  distanceKm: number | null;
}

export interface MapLaboratoryMarker {
  id: string;
  name: string;
  address: string;
  latitude: number;
  longitude: number;
  phone: string | null;
  distanceKm: number | null;
}

export interface MapProviderMarker {
  id: string;
  name: string;
  providerType: string;
  specialty: string | null;
  address: string;
  latitude: number;
  longitude: number;
  phone: string | null;
  telemedicineEnabled: boolean;
  onDuty: boolean;
  distanceKm: number | null;
}

export interface MapActiveRoute {
  incidentId: string;
  routeType: string;
  label: string;
  coordinates: number[][];
  distanceMeters: number;
  estimatedDurationSeconds: number;
  providerMode: string;
}

export interface MapRouteResponse {
  coordinates: number[][];
  distanceMeters: number;
  estimatedDurationSeconds: number;
  providerMode: string;
  attribution: string;
  disclaimer: string;
}

export interface MapFeedResponse {
  prototypeDisclaimer: string;
  generatedAt: string;
  roleScope: string;
  incidents: MapIncidentMarker[];
  responders: MapResponderMarker[];
  hospitals: HospitalItem[];
  aeds: AedMarker[];
  ambulances: AmbulanceMarker[];
  pharmacies?: MapPharmacyMarker[];
  bloodBanks?: MapBloodBankMarker[];
  laboratories?: MapLaboratoryMarker[];
  medicalProviders?: MapProviderMarker[];
  routes?: MapActiveRoute[];
}

export interface MapFilterState {
  priority: string;
  status: string;
  emergencyType: string;
  includeIncidents: boolean;
  includeResponders: boolean;
  includeHospitals: boolean;
  includeAeds: boolean;
  includeAmbulances: boolean;
  includePharmacies?: boolean;
  includeBloodBanks?: boolean;
  includeLaboratories?: boolean;
  includeProviders?: boolean;
  includeRoutes?: boolean;
}

export const DEFAULT_MAP_FILTERS: MapFilterState = {
  priority: '',
  status: '',
  emergencyType: '',
  includeIncidents: true,
  includeResponders: true,
  includeHospitals: true,
  includeAeds: true,
  includeAmbulances: true,
  includePharmacies: true,
  includeBloodBanks: true,
  includeLaboratories: true,
  includeProviders: true,
  includeRoutes: true,
};

// Notifications & STOMP Realtime
export interface NotificationItem {
  id: string;
  type: string;
  title: string;
  body: string;
  read: boolean;
  createdAt: string;
  category?: string | null;
  priority?: string | null;
  entityType?: string | null;
  entityId?: string | null;
  actionRoute?: string | null;
  payload?: Record<string, unknown> | null;
}

export interface NotificationPreferences {
  pushEnabled: boolean;
  emergencySoundEnabled: boolean;
  emergencyVibrationEnabled: boolean;
  quietHoursEnabled: boolean;
  quietHoursStart?: string | null;
  quietHoursEnd?: string | null;
  bloodDonationAlertsEnabled: boolean;
  pharmacyAlertsEnabled: boolean;
  labAlertsEnabled: boolean;
}

export interface UserNotificationWsEnvelope {
  notificationId: string;
  eventId: string;
  eventKey: string;
  eventType: string;
  notificationType: string;
  category: string | null;
  priority: string | null;
  title: string;
  body: string;
  entityType: string | null;
  entityId: string | null;
  actionRoute: string | null;
  unreadCount: number;
  read: boolean;
  createdAt: string;
}

export interface EccIncidentFeedEnvelope {
  eventType: string;
  incidentId: string;
  emergencyType: string;
  priority: string;
  status: string;
  triageTag: string | null;
  latitude: number;
  longitude: number;
  assignedRespondersCount: number;
  occurredAt: string;
}

export interface DisasterBroadcastEnvelope {
  eventType: string;
  active: boolean;
  disasterType: string | null;
  disasterLevel: string | null;
  affectedArea: string | null;
  activatedAt: string | null;
}

export interface PortalQueueEnvelope {
  eventType: string;
  portalType: string;
  organizationId: string;
  entityType: string;
  entityId: string;
  summary: string;
  occurredAt: string;
}

// Healthcare Domain DTOs
export interface PharmacyItem {
  id: string;
  name: string;
  address: string;
  latitude: number;
  longitude: number;
  phone: string | null;
  openingHours: string | null;
  verified: boolean;
  emergencySuppliesAvailable: boolean;
  ownerUserId: string | null;
  verificationStatus: string | null;
  createdAt: string;
  updatedAt: string;
}

export interface MedicineItem {
  id: string;
  name: string;
  activeIngredient: string | null;
  dosageForm: string | null;
  strength: string | null;
  category: string | null;
  manufacturer: string | null;
  emergencySupply: boolean;
  prescriptionRequired: boolean;
  createdAt: string;
}

export interface PharmacyInventoryItem {
  inventoryId: string;
  pharmacyId: string;
  medicineId: string;
  medicineName: string;
  activeIngredient: string | null;
  dosageForm: string | null;
  isEmergencySupply: boolean;
  prescriptionRequired: boolean;
  stockQuantity: number;
  unitPrice: number | null;
  updatedAt: string;
}

export interface MedicineOrderItem {
  id: string;
  userId: string;
  pharmacyId: string;
  medicineId: string;
  quantity: number;
  orderStatus: string;
  deliveryRequested: boolean;
  deliveryAddress: string | null;
  prescriptionReference: string | null;
  prescriptionVerified: boolean;
  prescriptionVerifiedBy: string | null;
  prescriptionVerifiedAt: string | null;
  rejectionReason: string | null;
  totalPrice: number | null;
  createdAt: string;
  updatedAt: string;
  medicineName: string | null;
  pharmacyName: string | null;
  patientDisplayName: string | null;
  prescriptionRequired: boolean;
  trackingCode: string | null;
}

export interface MedicineDonationItem {
  id: string;
  donorUserId: string;
  pharmacyId: string;
  medicineId: string | null;
  medicineName: string;
  activeIngredient: string | null;
  dosageForm: string | null;
  strength: string | null;
  quantity: number;
  allocatedQuantity: number;
  remainingQuantity: number;
  batchNumber: string | null;
  expiryDate: string;
  sealedPackagingConfirmed: boolean;
  isPrescriptionMedicine: boolean;
  status: string;
  rejectionReason: string | null;
  reviewedBy: string | null;
  reviewedAt: string | null;
  createdAt: string;
  updatedAt: string;
  pharmacyName: string | null;
  donorDisplayName: string | null;
  safetyDisclaimer: string | null;
}

export interface MedicineAssistanceItem {
  id: string;
  beneficiaryUserId: string;
  pharmacyId: string | null;
  medicineId: string | null;
  requestedMedicineName: string;
  quantityRequested: number;
  prescriptionReference: string | null;
  justificationNotes: string | null;
  status: string;
  allocatedDonationId: string | null;
  reviewedBy: string | null;
  reviewNotes: string | null;
  createdAt: string;
  updatedAt: string;
  pharmacyName: string | null;
  beneficiaryDisplayName: string | null;
}

export interface MedicalDeliveryItem {
  id: string;
  orderId: string;
  trackingCode: string;
  courierName: string | null;
  courierPhone: string | null;
  deliveryStatus: string;
  etaMinutes: number | null;
  pickupAddress: string | null;
  deliveryAddress: string | null;
  deliveredAt: string | null;
  createdAt: string;
  updatedAt: string;
  pharmacyId: string | null;
  pharmacyName: string | null;
  medicineName: string | null;
}

export interface BloodBankItem {
  id: string;
  name: string;
  address: string;
  latitude: number;
  longitude: number;
  phone: string | null;
  verified: boolean;
  ownerUserId: string | null;
  verificationStatus: string | null;
  createdAt: string;
  updatedAt: string;
}

export interface BloodInventoryItem {
  id: string;
  bloodBankId: string;
  bloodGroup: string;
  unitsAvailable: number;
  updatedAt: string;
  bloodBankName: string | null;
}

export interface BloodRequestItem {
  id: string;
  requesterId: string;
  bloodBankId: string | null;
  incidentId: string | null;
  bloodGroup: string;
  unitsRequested: number;
  urgency: string;
  status: string;
  inventoryDeducted: boolean;
  reviewedBy: string | null;
  reviewedAt: string | null;
  rejectionReason: string | null;
  createdAt: string;
  updatedAt: string;
  bloodBankName: string | null;
  requesterDisplayName: string | null;
}

export interface BloodDonorProfile {
  userId: string;
  reportedBloodGroup: string;
  available: boolean;
  lastDonationDate: string | null;
  latitude: number | null;
  longitude: number | null;
  eligibilityDisclaimerAccepted: boolean;
  notes: string | null;
  createdAt: string;
  updatedAt: string;
  preliminaryDisclaimer: string;
}

export interface BloodDonationOfferItem {
  id: string;
  donorUserId: string;
  bloodBankId: string | null;
  bloodRequestId: string | null;
  reportedBloodGroup: string;
  unitsOffered: number;
  status: string;
  appointmentAt: string | null;
  staffNotes: string | null;
  verifiedBy: string | null;
  createdAt: string;
  updatedAt: string;
  bloodBankName: string | null;
  donorDisplayName: string | null;
}

export interface MatchingDonorSummary {
  candidateLabel: string;
  reportedBloodGroup: string;
  exactGroupMatch: boolean;
  lastDonationDate: string | null;
  distanceKm: number | null;
}

export interface MatchingDonorsResponse {
  bloodRequestId: string;
  requestedBloodGroup: string;
  compatibleDonorGroups: string[];
  totalEligibleDonors: number;
  countsByBloodGroup: Record<string, number>;
  donors: MatchingDonorSummary[];
  preliminaryMatchDisclaimer: string;
}

export interface LaboratoryItem {
  id: string;
  name: string;
  address: string;
  latitude: number;
  longitude: number;
  phone: string | null;
  verified: boolean;
  ownerUserId: string | null;
  verificationStatus: string | null;
  createdAt: string;
  updatedAt: string;
}

export interface LabServiceItem {
  id: string;
  laboratoryId: string;
  serviceName: string;
  category: string | null;
  turnaroundHours: number | null;
  price: number | null;
  preparationInstructions: string | null;
  available: boolean;
  homeCollectionSupported: boolean;
  sampleType: string | null;
  labName: string | null;
}

export interface LabAppointmentItem {
  id: string;
  userId: string;
  laboratoryId: string;
  labServiceId: string;
  scheduledAt: string | null;
  status: string;
  resultSummary: string | null;
  homeCollection: boolean;
  collectionAddress: string | null;
  resultFileUrl: string | null;
  resultMetrics: Record<string, unknown> | null;
  clinicianDisclaimer: string | null;
  verifiedBy: string | null;
  completedAt: string | null;
  createdAt: string;
  updatedAt: string;
  labName: string | null;
  serviceName: string | null;
  patientDisplayName: string | null;
}

export interface LabReportItem {
  appointmentId: string;
  status: string;
  resultSummary: string;
  resultMetrics: Record<string, unknown> | null;
  resultFileUrl: string | null;
  clinicianDisclaimer: string;
  completedAt: string | null;
  updatedAt: string | null;
  labName: string | null;
  serviceName: string | null;
}

export interface MedicalProviderItem {
  id: string;
  name: string;
  providerType: string;
  specialty: string | null;
  address: string;
  latitude: number;
  longitude: number;
  phone: string | null;
  verified: boolean;
  telemedicineEnabled: boolean;
  ownerUserId: string | null;
  onDuty: boolean;
  consultationFee: number | null;
  bio: string | null;
  createdAt: string;
  updatedAt: string;
}

export interface ProviderAppointmentItem {
  id: string;
  userId: string;
  providerId: string;
  scheduledAt: string | null;
  appointmentType: string;
  status: string;
  chiefComplaint: string | null;
  createdAt: string;
  updatedAt: string;
  providerName: string | null;
  specialty: string | null;
  patientDisplayName: string | null;
}

export interface DoctorCaseItem {
  incidentId: string;
  emergencyType: string;
  status: string;
  priority: string;
  triageTag: string | null;
  latitude: number;
  longitude: number;
  assignedHospitalId: string | null;
  assignedHospitalName: string | null;
  assignedAmbulanceId: string | null;
  etaToHospitalMinutes: number | null;
  createdAt: string;
  handoverId: string | null;
  handoverStatus: string | null;
  triageSummary: string | null;
  vitalSigns: string | null;
  allergyAlerts: string | null;
  handoverTransferredAt: string | null;
}

export interface DoctorCasesResponse {
  doctorUserId: string;
  providerId: string | null;
  providerName: string | null;
  onDuty: boolean;
  telemedicineEnabled: boolean;
  cases: DoctorCaseItem[];
}

export interface MedicalHandoverItem {
  id: string;
  incidentId: string;
  emsResponderId: string;
  receivingHospitalId: string;
  receivingStaffName: string | null;
  triageSummary: string | null;
  vitalSigns: string | null;
  interventionsAdministered: string | null;
  allergyAlerts: string | null;
  medicationNotes: string | null;
  handoverStatus: string;
  transferredAt: string | null;
  acknowledgedAt: string | null;
  acknowledgedBy: string | null;
  assignedDoctorId: string | null;
  handoverNotes: string | null;
  createdAt: string;
  receivingHospitalName: string | null;
  emsResponderName: string | null;
}

// Disaster Mode
export interface DisasterStatus {
  active: boolean;
  disasterType: string | null;
  disasterLevel: string | null;
  affectedArea: string | null;
  activatedAt: string | null;
  activeIncidentsCount: number;
  respondersMobilizedCount: number;
  sourceType: string;
  prototypeDisclaimer: string;
}

export interface MassCasualtyIncident {
  id: string;
  emergencyType: string;
  status: string;
  priority: string;
  triageTag: string | null;
  latitude: number;
  longitude: number;
  notes: string | null;
  createdAt: string;
  assignedRespondersCount: number;
}

export interface DisasterOverview {
  status: DisasterStatus;
  priorityQueue: MassCasualtyIncident[];
  redCount: number;
  yellowCount: number;
  greenCount: number;
  blackCount: number;
}

// Admin
export interface AdminOverview {
  totalUsers: number;
  totalVolunteers: number;
  pendingVolunteerVerifications: number;
  activeIncidents: number;
  totalHospitals: number;
  totalAmbulances: number;
  totalAeds: number;
}

export interface AdminUserSummary {
  id: string;
  email: string;
  displayName: string;
  enabled: boolean;
  roles: string[];
  createdAt: string;
}

export interface AdminVolunteerSummary {
  userId: string;
  email: string;
  displayName: string;
  verified: boolean;
  available: boolean;
  latitude: number | null;
  longitude: number | null;
  updatedAt: string | null;
}

export interface AuditLogEntry {
  id: string;
  actorId: string | null;
  action: string;
  entityType: string;
  entityId: string | null;
  traceId: string | null;
  createdAt: string;
}

export interface PendingOrganizationItem {
  orgType: string;
  id: string;
  name: string;
  registrationNumber: string | null;
  address: string | null;
  phone: string | null;
  ownerUserId: string | null;
  ownerEmail: string | null;
  status: string;
  verified: boolean;
  latitude: number | null;
  longitude: number | null;
  createdAt: string;
}

export interface VerifyOrganizationResponse {
  orgType: string;
  id: string;
  name: string;
  verified: boolean;
  verificationStatus: string;
  linkedHospitalId: string | null;
  notes: string | null;
  reviewedAt: string;
}

// Volunteer
export interface VolunteerProfile {
  verified: boolean;
  available: boolean;
  location: IncidentLocation | null;
  certificationValid: boolean;
  skills: string[];
  dispatchEligible: boolean;
}

export interface VolunteerIncidentPreview {
  id: string;
  emergencyType: string;
  priority: string;
  location: IncidentLocation;
  createdAt: string;
}

export interface NearbyIncident {
  incident: VolunteerIncidentPreview;
  distanceKm: number;
  estimatedEtaMinutes: number;
  matchingSkills: string[];
}

export interface VolunteerMission {
  id: string;
  status: string;
  estimatedEtaMinutes: number;
  incident: VolunteerIncidentPreview;
  acceptedAt: string | null;
  arrivedAt: string | null;
  completedAt: string | null;
  taskType: string | null;
  taskNotes: string | null;
}

export interface VolunteerDashboard {
  profile: VolunteerProfile;
  activeMission: VolunteerMission | null;
  nearbyEligibleIncidents: number;
}

export type AppLang = 'en' | 'ar';

export const R5_PROTOTYPE_DISCLAIMER =
  'Safety Notice (Prototype Only): Smart Aid is a safety-aware software prototype for coordination and scientific evaluation. It is NOT a certified medical device, diagnostic system, replacement for official emergency services (123 / 911), or live link to real hospitals.';

export const R5_PROTOTYPE_DISCLAIMER_AR =
  'إشعار السلامة (نموذج أولي فقط): Smart Aid هو نموذج برمجي أولي مراعٍ للسلامة للتنسيق والتقييم العلمي فقط. وهو ليس جهازاً طبياً معتمداً، ولا نظام تشخيص آلياً، ولا بديلاً عن خدمات الطوارئ الرسمية (123 / 911)، ولا اتصالاً فعلياً بالمستشفيات الحقيقية.';

export function parseApiErrorMessage(err: unknown, fallback: string): string {
  const httpErr = err as { error?: ApiErrorPayload | string; status?: number; message?: string } | null;
  const payload = httpErr?.error;
  if (payload && typeof payload === 'object') {
    const code = typeof payload.code === 'string' ? payload.code.trim() : '';
    const msg = typeof payload.message === 'string' ? payload.message.trim() : '';
    if (code && msg) return `${code}: ${msg}`;
    if (msg) return msg;
    if (code) return code;
  }
  if (typeof payload === 'string' && payload.trim()) {
    return payload.trim();
  }
  return fallback;
}

export function isNetworkError(err: unknown): boolean {
  const status = (err as { status?: number } | null)?.status;
  return status === 0 || status === 502 || status === 504;
}
