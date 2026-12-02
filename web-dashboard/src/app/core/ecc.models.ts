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

export interface ResponderAssignmentItem {
  volunteerId: string;
  taskType?: string;
  taskNotes?: string;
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

export interface MapFeedResponse {
  prototypeDisclaimer: string;
  generatedAt: string;
  roleScope: string;
  incidents: MapIncidentMarker[];
  responders: MapResponderMarker[];
  hospitals: HospitalItem[];
  aeds: AedMarker[];
  ambulances: AmbulanceMarker[];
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
};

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
