import { AppLang } from './ecc.models';

export interface EccStrings {
  langGroupAria: string;
  langEn: string;
  langAr: string;
  skipToMain: string;
  heroBadge: string;
  heroBrandName: string;
  heroBrandTeam: string;
  heroHeadlineLine1: string;
  heroHeadlineLine2: string;
  heroCopy: string;
  pillar1Title: string;
  pillar1Sub: string;
  pillar2Title: string;
  pillar2Sub: string;
  pillar3Title: string;
  pillar3Sub: string;
  authBrand: string;
  authTitle: string;
  authSub: string;
  emailLabel: string;
  passwordLabel: string;
  passwordPlaceholder: string;
  showPass: string;
  hidePass: string;
  showPassAria: string;
  hidePassAria: string;
  authenticating: string;
  enterCommandCenter: string;
  sandboxTitle: string;
  sandboxPill: string;
  roleAdmin: string;
  roleEms: string;
  roleHospital: string;
  rolePharmacist: string;
  roleBloodBank: string;
  roleLab: string;
  roleDoctor: string;
  roleVolunteer: string;
  roleUser: string;
  sidebarTitle: string;
  sidebarSub: string;
  menuToggleAria: string;
  liveSync: string;
  syncPaused: string;
  stompLive: string;
  stompReconnecting: string;
  stompOffline: string;
  on: string;
  off: string;
  opsSection: string;
  portalsSection: string;
  govSection: string;
  navOverview: string;
  navCitizen: string;
  navVolunteer: string;
  navEms: string;
  navMap: string;
  navDisaster: string;
  navHospitals: string;
  navDoctor: string;
  navPharmacy: string;
  navBloodBank: string;
  navLab: string;
  navProviders: string;
  navAdmin: string;
  navAnalytics: string;
  navNotifications: string;
  lastSyncLabel: string;
  signOut: string;
  headerEyebrow: string;
  demoChip: string;
  pageTitles: {
    overview: string;
    citizen: string;
    volunteer: string;
    ems: string;
    map: string;
    disaster: string;
    hospitals: string;
    doctor: string;
    pharmacy: string;
    bloodbank: string;
    laboratory: string;
    providers: string;
    admin: string;
    analytics: string;
    notifications: string;
  };
  pageSubtitle: string;
  refreshNow: string;
  dismissAria: string;
  backendOfflineBanner: string;
  sessionExpiredBanner: string;
  accessDeniedBanner: string;
  retrySync: string;
  // Notifications & Audio
  notifBellAria: string;
  notifTitle: string;
  notifUnreadOnly: string;
  notifAllCategories: string;
  notifMarkAllRead: string;
  notifEmpty: string;
  notifOpenTarget: string;
  notifMarkRead: string;
  notifSoundOn: string;
  notifSoundOff: string;
  notifBrowserAsk: string;
  notifBrowserGranted: string;
  notifBrowserDenied: string;
  notifPrefsTitle: string;
  notifSavePrefs: string;
  sosLiveAlertTitle: string;
  sosViewIncident: string;
  // Overview & EMS
  kpiActiveSos: string;
  kpiCriticalPriority: string;
  kpiHospitals: string;
  kpiSmartErReady: string;
  kpiFleetAeds: string;
  kpiFleetMeta: string;
  kpiCareQueue: string;
  kpiCareMeta: string;
  queueTitle: string;
  queueSub: string;
  filterIncidentsPlaceholder: string;
  activeCountSuffix: string;
  noIncidentsMsg: string;
  btnSmartEr: string;
  btnResponders: string;
  btnAssignEms: string;
  btnDetails: string;
  smartErPanelTitle: string;
  close: string;
  fleetTitle: string;
  fleetSub: string;
  noAmbulancesMsg: string;
  // Tables & Common labels
  colIncidentId: string;
  colType: string;
  colPriority: string;
  colStatus: string;
  colCoords: string;
  colCreated: string;
  colActions: string;
  colCallSign: string;
  colOpStatus: string;
  colLocation: string;
  colHospital: string;
  colLastVerified: string;
  colCongestionPresets: string;
  colAction: string;
  colIncident: string;
  colTriageSummary: string;
  colVitalSigns: string;
  colInterventions: string;
  colOrderId: string;
  colMedicine: string;
  colPatient: string;
  colQty: string;
  colFulfillment: string;
  colAddress: string;
  colTrackingCode: string;
  colCourier: string;
  colEtaCol: string;
  colDestination: string;
  colBloodGroup: string;
  colUnits: string;
  colUrgency: string;
  colAppointmentId: string;
  colScheduled: string;
  colResultSummary: string;
  colBookingId: string;
  colComplaint: string;
  colName: string;
  colEmail: string;
  colAssignedRoles: string;
  colResponderName: string;
  colVerified: string;
  colAvailability: string;
  colEntity: string;
  colTimestamp: string;
  colTraceId: string;
  // Hospital
  hospTitle: string;
  hospSub: string;
  verified: string;
  unverified: string;
  demoSandbox: string;
  liveCongestionLabel: string;
  edited: string;
  saveCapacity: string;
  reset: string;
  noHospitalsMsg: string;
  handoverTitle: string;
  handoverSub: string;
  ackReceipt: string;
  noHandoversMsg: string;
  // Analytics
  demoBaseline: string;
  dbComputed: string;
  avgResponse: string;
  volAcceptance: string;
  minUnit: string;
  smartErMeanScore: string;
  nearestBaseline: string;
  randomBaseline: string;
  totalIncidents: string;
  resolvedLabel: string;
  strategyCompTitle: string;
  strategyReqMsg: string;
  roleScopedNotice: string;
  sandboxSectionTitle: string;
  sandboxSectionSub: string;
  adaptersLabel: string;
  noAdaptersMsg: string;
  // Spatial Map
  mapTitle: string;
  mapSubPrefix: string;
  mapScopeLabel: string;
  mapUpdatedLabel: string;
  syncMap: string;
  syncingMap: string;
  resetFilters: string;
  r5NoticeLabel: string;
  priorityLabel: string;
  allPriorities: string;
  statusLabel: string;
  allActiveStatus: string;
  typeLabel: string;
  allTypes: string;
  layerGroupAria: string;
  layerIncidents: string;
  layerResponders: string;
  layerHospitals: string;
  layerAeds: string;
  layerAmbulances: string;
  layerPharmacies: string;
  layerBloodBanks: string;
  layerLabs: string;
  layerProviders: string;
  layerRoutes: string;
  toolbarAria: string;
  zoomInAria: string;
  zoomOutAria: string;
  fitAll: string;
  cairoCenter: string;
  mapRegionAria: string;
  svgCanvasAria: string;
  mapModeStreet: string;
  mapModeFallback: string;
  mapToggleFallback: string;
  mapToggleStreet: string;
  mapLocateMe: string;
  mapGeoDenied: string;
  mapRouteCompute: string;
  mapRouteClear: string;
  mapRouteDisclaimer: string;
  legendIncident: string;
  legendResponder: string;
  legendHospital: string;
  legendAed: string;
  legendAmbulance: string;
  legendPharmacy: string;
  legendBloodBank: string;
  legendLab: string;
  legendProvider: string;
  omittedGpsSuffix: string;
  drawerAria: string;
  inspectSmartEr: string;
  dispatchResponders: string;
  incidentId: string;
  status: string;
  priorityTriage: string;
  assignedResponders: string;
  notesSummary: string;
  noNotes: string;
  volunteerId: string;
  availability: string;
  available: string;
  unavailable: string;
  activeMission: string;
  standby: string;
  taskType: string;
  skills: string;
  general: string;
  verification: string;
  verifiedLabel: string;
  pendingLabel: string;
  liveCongestion: string;
  specialties: string;
  resources: string;
  resourceType: string;
  verifiedYes: string;
  verifiedNo: string;
  callSign: string;
  opStatus: string;
  // Responder Dispatch Panel
  dispatchAria: string;
  dispatchTitle: string;
  dispatchSubPre: string;
  dispatchSubMid: string;
  dispatchSubPost: string;
  syncDetail: string;
  assignedRespondersTitle: string;
  maxActiveBadge: string;
  rankedCandidatesTitle: string;
  selectedLabel: string;
  loadingDetail: string;
  colResponder: string;
  colTask: string;
  colEta: string;
  noAssignedResponders: string;
  noCandidates: string;
  alreadyAssigned: string;
  activeMissionOn: string;
  taskRole: string;
  customTaskOption: string;
  customTaskLabel: string;
  customTaskPlaceholder: string;
  dispatchNotes: string;
  dispatchNotesPlaceholder: string;
  maxAssignedMsg: string;
  selectUpToPre: string;
  selectUpToPost: string;
  readyToAssignPre: string;
  readyToAssignPost: string;
  assigning: string;
  assignSelectedBtn: string;
  unavailableStatusPre: string;
  unavailableStatusPost: string;
  // Safety Disclaimers for Healthcare Portals
  bloodSafetyDisclaimer: string;
  pharmacySafetyDisclaimer: string;
  labSafetyDisclaimer: string;
  disasterDisclaimer: string;
  smartErDisclaimer: string;
  // Portal labels
  submit: string;
  cancel: string;
  save: string;
  approve: string;
  reject: string;
  confirm: string;
  complete: string;
  dispatch: string;
  downloadFile: string;
  uploadFile: string;
  noData: string;
  loadingLabel: string;
}

export const ENUM_LABELS: Record<AppLang, Record<string, string>> = {
  en: {
    CRITICAL: 'Critical',
    HIGH: 'High',
    STANDARD: 'Standard',
    LOW: 'Low',
    URGENT: 'Urgent',
    ROUTINE: 'Routine',
    STAT: 'STAT',
    NEW: 'New',
    SEARCHING: 'Searching Responders',
    RESPONDER_ASSIGNED: 'Responder Assigned',
    EMS_ASSIGNED: 'EMS Assigned',
    AMBULANCE_ASSIGNED: 'Ambulance Assigned',
    IN_TRANSIT: 'In Transit',
    HOSPITAL_SELECTED: 'Hospital Selected',
    AT_HOSPITAL: 'At Hospital',
    RESOLVED: 'Resolved',
    CANCELLED: 'Cancelled',
    CARDIAC: 'Cardiac',
    TRAUMA: 'Trauma',
    ACCIDENT: 'Accident',
    MEDICAL: 'Medical',
    OTHER: 'Other',
    PENDING: 'Pending',
    APPROVED: 'Approved',
    ALLOCATED: 'Allocated',
    PARTIAL: 'Partial',
    DISPATCHED: 'Dispatched',
    FULFILLED: 'Fulfilled',
    REJECTED: 'Rejected',
    PLACED: 'Placed',
    RX_PENDING: 'Rx Review Pending',
    CONFIRMED: 'Confirmed',
    DISPENSED: 'Dispensed',
    COMPLETED: 'Completed',
    BOOKED: 'Booked',
    SAMPLE_COLLECTED: 'Sample Collected',
    IN_PROGRESS: 'In Progress',
    SCHEDULED: 'Scheduled',
    ASSIGNED: 'Assigned',
    PICKED_UP: 'Picked Up',
    DELIVERED: 'Delivered',
    FAILED: 'Failed',
    AVAILABLE: 'Available',
    EN_ROUTE: 'En Route',
    ARRIVED: 'Arrived',
    TRANSPORTING: 'Transporting',
    SUBMITTED: 'Submitted',
    INSPECTION_SCHEDULED: 'Inspection Scheduled',
    APPROVED_STOCKED: 'Approved & Stocked',
    EXPIRED_BLOCKED: 'Expired (Blocked)',
    UNDER_REVIEW: 'Under Review',
    READY_FOR_PICKUP: 'Ready for Pickup',
    OFFERED: 'Offered',
    SCREENING_PENDING: 'Screening Pending',
    DEFERRED: 'Deferred',
    RED: 'Red (Immediate)',
    YELLOW: 'Yellow (Delayed)',
    GREEN: 'Green (Minor)',
    BLACK: 'Black (Expectant)',
    ACTIVE_MISSION: 'Active Mission',
    OFFLINE: 'Offline',
  },
  ar: {
    CRITICAL: 'حرج',
    HIGH: 'مرتفع',
    STANDARD: 'قياسي',
    LOW: 'منخفض',
    URGENT: 'عاجل',
    ROUTINE: 'روتيني',
    STAT: 'فوري',
    NEW: 'جديد',
    SEARCHING: 'جارٍ البحث عن مستجيبين',
    RESPONDER_ASSIGNED: 'تم تعيين مستجيب',
    EMS_ASSIGNED: 'تم تعيين الإسعاف',
    AMBULANCE_ASSIGNED: 'تم تخصيص سيارة إسعاف',
    IN_TRANSIT: 'في الطريق',
    HOSPITAL_SELECTED: 'تم اختيار المستشفى',
    AT_HOSPITAL: 'في المستشفى',
    RESOLVED: 'تمت المعالجة',
    CANCELLED: 'ملغى',
    CARDIAC: 'قلبي',
    TRAUMA: 'إصابة بالغة',
    ACCIDENT: 'حادث',
    MEDICAL: 'طبي',
    OTHER: 'أخرى',
    PENDING: 'قيد الانتظار',
    APPROVED: 'معتمد',
    ALLOCATED: 'تم التخصيص',
    PARTIAL: 'تخصيص جزئي',
    DISPATCHED: 'تم الإرسال',
    FULFILLED: 'مكتمل الصرف',
    REJECTED: 'مرفوض',
    PLACED: 'تم الطلب',
    RX_PENDING: 'بانتظار مراجعة الوصفة',
    CONFIRMED: 'مؤكد',
    DISPENSED: 'تم الصرف',
    COMPLETED: 'مكتمل',
    BOOKED: 'محجوز',
    SAMPLE_COLLECTED: 'تم سحب العينة',
    IN_PROGRESS: 'قيد التحليل',
    SCHEDULED: 'مجدول',
    ASSIGNED: 'معيّن',
    PICKED_UP: 'تم الاستلام',
    DELIVERED: 'تم التسليم',
    FAILED: 'فشل',
    AVAILABLE: 'متاح',
    EN_ROUTE: 'في الطريق',
    ARRIVED: 'وصل',
    TRANSPORTING: 'ينقل المريض',
    SUBMITTED: 'مُقدَّم',
    INSPECTION_SCHEDULED: 'مجدول للفحص',
    APPROVED_STOCKED: 'معتمد ومخزّن',
    EXPIRED_BLOCKED: 'منتهي الصلاحية (محظور)',
    UNDER_REVIEW: 'قيد المراجعة',
    READY_FOR_PICKUP: 'جاهز للاستلام',
    OFFERED: 'معروض',
    SCREENING_PENDING: 'بانتظار الفحص',
    DEFERRED: 'مؤجل',
    RED: 'أحمر (فوري)',
    YELLOW: 'أصفر (مؤجل)',
    GREEN: 'أخضر (طفيف)',
    BLACK: 'أسود (حرج للغاية)',
    ACTIVE_MISSION: 'مهمة نشطة',
    OFFLINE: 'غير متصل',
  },
};

export function translateEnum(lang: AppLang, code: unknown): string {
  const key = String(code ?? '').trim().toUpperCase();
  if (!key) return '—';
  return ENUM_LABELS[lang][key] ?? String(code);
}

export const ECC_I18N: Record<AppLang, EccStrings> = {
  en: {
    langGroupAria: 'Language switcher',
    langEn: 'EN',
    langAr: 'العربية',
    skipToMain: 'Skip to main content',
    heroBadge: 'SMART AID • ECC v2.1',
    heroBrandName: 'Smart Aid',
    heroBrandTeam: 'Team FirstLine • Connected Healthcare',
    heroHeadlineLine1: 'The Right Help.',
    heroHeadlineLine2: 'At the Right Time.',
    heroCopy:
      'Unified command center bridging real-time citizen SOS dispatches, Smart ER multi-factor hospital routing, and 9 connected medical portals.',
    pillar1Title: 'Live Mobile-to-ECC Telemetry',
    pillar1Sub: 'Real-time STOMP WebSocket sync & REST fallback with APK dispatches',
    pillar2Title: 'Smart ER Multi-Factor Scoring',
    pillar2Sub: 'Travel time, hospital capability, specialty & live congestion',
    pillar3Title: '9-Role Connected Care Network',
    pillar3Sub: 'EMS, Hospitals, Pharmacies, Blood Banks, Labs & Doctors',
    authBrand: 'SMART AID • ECC COMMAND',
    authTitle: 'Emergency Command Center',
    authSub:
      'Sign in with your operational operator credentials to access live dispatch and healthcare portals.',
    emailLabel: 'Operator Email',
    passwordLabel: 'Password',
    passwordPlaceholder: 'Enter operator password',
    showPass: 'Show',
    hidePass: 'Hide',
    showPassAria: 'Show password',
    hidePassAria: 'Hide password',
    authenticating: 'Authenticating...',
    enterCommandCenter: 'Enter Command Center',
    sandboxTitle: 'DEMO • Local Sandbox Roles (All 9 Roles)',
    sandboxPill: '9 RBAC Portals',
    roleAdmin: 'Admin / ECC',
    roleEms: 'EMS',
    roleHospital: 'Hospital',
    rolePharmacist: 'Pharmacist',
    roleBloodBank: 'Blood Bank',
    roleLab: 'Lab Staff',
    roleDoctor: 'Doctor',
    roleVolunteer: 'Volunteer',
    roleUser: 'Citizen',
    sidebarTitle: 'SMART AID',
    sidebarSub: 'Command Center v2.1',
    menuToggleAria: 'Toggle navigation menu',
    liveSync: 'LIVE SYNC • 5s',
    syncPaused: 'SYNC PAUSED',
    stompLive: 'STOMP LIVE • WS',
    stompReconnecting: 'WS RECONNECTING…',
    stompOffline: 'WS DISCONNECTED • POLL',
    on: 'ON',
    off: 'OFF',
    opsSection: 'OPERATIONS',
    portalsSection: 'CARE PORTALS',
    govSection: 'GOVERNANCE & INSIGHTS',
    navOverview: 'Live Command & SOS',
    navCitizen: 'Citizen Portal',
    navVolunteer: 'Volunteer Field',
    navEms: 'EMS Dispatch',
    navMap: 'Spatial Map',
    navDisaster: 'Disaster & Triage',
    navHospitals: 'Hospital Portal',
    navDoctor: 'Doctor Portal',
    navPharmacy: 'Pharmacy Portal',
    navBloodBank: 'Blood Bank Portal',
    navLab: 'Laboratory Portal',
    navProviders: 'Labs & Care Services',
    navAdmin: 'Admin & Verification',
    navAnalytics: 'Smart ER Analytics',
    navNotifications: 'Notifications',
    lastSyncLabel: 'Last sync:',
    signOut: 'Sign Out',
    headerEyebrow: 'SMART AID ECC',
    demoChip: 'DEMO • LOCAL_SANDBOX',
    pageTitles: {
      overview: 'Emergency Operations Center — Live Incident Feed',
      citizen: 'Citizen SOS & Connected Healthcare Portal',
      volunteer: 'Volunteer First-Responder Field Console',
      ems: 'EMS Operations — Live Dispatch, Fleet & Handovers',
      map: 'Interactive Street-Level Operations Map',
      disaster: 'Mass-Casualty Disaster Mode & START Triage',
      hospitals: 'Hospital ER Portal — Incoming Cases & Capacity',
      doctor: 'Medical Doctor Portal — Duty, Cases & Consultations',
      pharmacy: 'Smart Pharmacy Portal — Catalog, Rx & Donations',
      bloodbank: 'Smart Blood Bank Portal — Stock, Triage & Donors',
      laboratory: 'Smart Laboratory Portal — Tests, Queue & Reports',
      providers: 'Diagnostic Labs & Medical Services',
      admin: 'System Administration, Org Verification & Audit',
      analytics: 'Smart ER Research Benchmark & Analytics',
      notifications: 'Unified Notification Center & Preferences',
    },
    pageSubtitle:
      'All requests submitted from the Smart Aid Mobile APK synchronize directly with this operational console.',
    refreshNow: 'Refresh Now',
    dismissAria: 'Dismiss notification',
    backendOfflineBanner: 'Backend offline: Spring Boot API is unreachable. All database records remain safe in PostgreSQL; retrying sync.',
    sessionExpiredBanner: 'Your session has expired. Please sign in again to continue.',
    accessDeniedBanner: 'Access restricted: your current role does not permit viewing that portal.',
    retrySync: 'Retry Sync',
    notifBellAria: 'Open notifications drawer',
    notifTitle: 'Notifications',
    notifUnreadOnly: 'Unread only',
    notifAllCategories: 'All Categories',
    notifMarkAllRead: 'Mark all read',
    notifEmpty: 'No notifications in this view.',
    notifOpenTarget: 'Open',
    notifMarkRead: 'Mark read',
    notifSoundOn: 'Alert Chime: ON',
    notifSoundOff: 'Alert Chime: MUTED',
    notifBrowserAsk: 'Enable Browser Alerts',
    notifBrowserGranted: 'Browser Alerts Enabled',
    notifBrowserDenied: 'Browser Alerts Blocked',
    notifPrefsTitle: 'Alert & Channel Preferences',
    notifSavePrefs: 'Save Preferences',
    sosLiveAlertTitle: 'LIVE EMERGENCY ALERT',
    sosViewIncident: 'Open Case',
    kpiActiveSos: 'Active SOS Incidents',
    kpiCriticalPriority: 'Critical Priority:',
    kpiHospitals: 'Verified Hospitals',
    kpiSmartErReady: 'Smart ER Multi-Factor Ready',
    kpiFleetAeds: 'Fleet & AED Units',
    kpiFleetMeta: 'Ambulances / Verified AEDs',
    kpiCareQueue: 'Connected Care Queue',
    kpiCareMeta: 'Orders • Blood • Handovers',
    queueTitle: 'Live Emergency Incident Queue (Mobile APK → ECC)',
    queueSub: 'Real-time SOS reports submitted by citizens appear immediately below.',
    filterIncidentsPlaceholder: 'Filter by type, status, priority...',
    activeCountSuffix: 'Active',
    noIncidentsMsg:
      'No matching active incidents in queue (or sign in as EMS / Admin to view ECC dispatch queue).',
    btnSmartEr: 'Smart ER',
    btnResponders: 'Responders',
    btnAssignEms: 'Assign EMS',
    btnDetails: 'Details & Fleet',
    smartErPanelTitle: 'Smart ER Multi-Factor Hospital Recommendations — Incident',
    close: 'Close',
    fleetTitle: 'Ambulance Fleet Telemetry & AED Units',
    fleetSub: 'Registered emergency response units synchronized across the platform.',
    noAmbulancesMsg: 'No ambulance units loaded.',
    colIncidentId: 'Incident ID',
    colType: 'Type',
    colPriority: 'Priority',
    colStatus: 'Status',
    colCoords: 'Coordinates',
    colCreated: 'Created',
    colActions: 'Actions',
    colCallSign: 'Call Sign',
    colOpStatus: 'Operational Status',
    colLocation: 'Location',
    colHospital: 'Hospital',
    colLastVerified: 'Last Verified',
    colCongestionPresets: 'Congestion Gauge & Presets',
    colAction: 'Action',
    colIncident: 'Incident',
    colTriageSummary: 'Triage Summary',
    colVitalSigns: 'Vital Signs',
    colInterventions: 'Interventions',
    colOrderId: 'Order ID',
    colMedicine: 'Medicine',
    colPatient: 'Patient',
    colQty: 'Qty',
    colFulfillment: 'Fulfillment',
    colAddress: 'Address',
    colTrackingCode: 'Tracking Code',
    colCourier: 'Courier',
    colEtaCol: 'ETA',
    colDestination: 'Destination',
    colBloodGroup: 'Blood Group',
    colUnits: 'Units',
    colUrgency: 'Urgency',
    colAppointmentId: 'Appointment',
    colScheduled: 'Scheduled',
    colResultSummary: 'Result Summary',
    colBookingId: 'Booking ID',
    colComplaint: 'Chief Complaint',
    colName: 'Name',
    colEmail: 'Email',
    colAssignedRoles: 'Assigned Roles',
    colResponderName: 'Responder',
    colVerified: 'Verified',
    colAvailability: 'Availability',
    colEntity: 'Entity',
    colTimestamp: 'Timestamp',
    colTraceId: 'Trace ID',
    hospTitle: 'Real-Time Hospital Capacity & Congestion Control',
    hospSub: 'Authorized Hospital Staff, EMS, and Admin updates refresh Smart ER scoring immediately.',
    verified: 'VERIFIED',
    unverified: 'UNVERIFIED',
    demoSandbox: 'DEMO • SANDBOX',
    liveCongestionLabel: 'Live:',
    edited: 'Edited',
    saveCapacity: 'Save Capacity',
    reset: 'Reset',
    noHospitalsMsg: 'No hospitals available.',
    handoverTitle: 'Pending EMS-to-Hospital Medical Handovers',
    handoverSub: 'Structured clinical handovers awaiting receiving ER confirmation.',
    ackReceipt: 'Acknowledge Receipt',
    noHandoversMsg: 'No pending EMS handovers awaiting hospital confirmation.',
    demoBaseline: 'DEMO BASELINE',
    dbComputed: 'DATABASE COMPUTED',
    avgResponse: 'Avg Response:',
    volAcceptance: 'Volunteer Acceptance:',
    minUnit: 'min',
    smartErMeanScore: 'Smart ER Mean Score',
    nearestBaseline: 'Nearest-Only Baseline',
    randomBaseline: 'Seeded Random Baseline',
    totalIncidents: 'Total Recorded Incidents',
    resolvedLabel: 'Resolved:',
    strategyCompTitle: 'Empirical Strategy Comparison Summary',
    strategyReqMsg: 'Smart ER strategy comparison requires EMS or Admin operator privileges.',
    roleScopedNotice:
      'Role-scoped view: Detailed Smart ER benchmark simulation is visible to EMS and Admin coordinators. Operational overview metrics and sandbox adapter transparency remain visible below.',
    sandboxSectionTitle: 'Sandbox & External Integration Adapter Transparency (R5)',
    sandboxSectionSub:
      'Explicit disclosure of simulated/heuristic adapters in this prototype environment.',
    adaptersLabel: 'Adapters',
    noAdaptersMsg: 'No sandbox adapter status entries loaded yet.',
    mapTitle: 'Live Spatial Operations Map (RBAC-Scoped Feed)',
    mapSubPrefix: 'Street-level OpenStreetMap & fallback Cairo projection consuming',
    mapScopeLabel: 'Scope:',
    mapUpdatedLabel: 'Updated',
    syncMap: 'Sync Map Feed',
    syncingMap: 'Syncing…',
    resetFilters: 'Reset Filters',
    r5NoticeLabel: 'R5 Prototype Notice:',
    priorityLabel: 'Priority',
    allPriorities: 'All Priorities',
    statusLabel: 'Incident Status',
    allActiveStatus: 'All Active (Non-Terminal)',
    typeLabel: 'Emergency Type',
    allTypes: 'All Types',
    layerGroupAria: 'Map Entity Layers',
    layerIncidents: 'Incidents',
    layerResponders: 'Responders',
    layerHospitals: 'Hospitals',
    layerAeds: 'AEDs',
    layerAmbulances: 'Ambulances',
    layerPharmacies: 'Pharmacies',
    layerBloodBanks: 'Blood Banks',
    layerLabs: 'Labs',
    layerProviders: 'Doctors',
    layerRoutes: 'Routes',
    toolbarAria: 'Map Viewport Controls',
    zoomInAria: 'Zoom in',
    zoomOutAria: 'Zoom out',
    fitAll: 'Fit All',
    cairoCenter: 'Cairo',
    mapRegionAria: 'Interactive Spatial Map Canvas',
    svgCanvasAria: 'Interactive Smart Aid Cairo Spatial Map',
    mapModeStreet: 'OpenStreetMap Street View',
    mapModeFallback: 'Offline Coordinate Fallback',
    mapToggleFallback: 'Fallback Vector',
    mapToggleStreet: 'Street Map',
    mapLocateMe: 'My Location',
    mapGeoDenied: 'Location permission denied or unavailable in this browser.',
    mapRouteCompute: 'Estimate Route',
    mapRouteClear: 'Clear Route',
    mapRouteDisclaimer: 'Estimated prototype route only; no live traffic telemetry or guaranteed ETA.',
    legendIncident: 'Incident (Diamond)',
    legendResponder: 'Responder (Circle)',
    legendHospital: 'Hospital (Cross)',
    legendAed: 'AED (Triangle)',
    legendAmbulance: 'Ambulance (Hexagon)',
    legendPharmacy: 'Pharmacy',
    legendBloodBank: 'Blood Bank',
    legendLab: 'Laboratory',
    legendProvider: 'Doctor / Clinic',
    omittedGpsSuffix: 'unit(s) without GPS omitted',
    drawerAria: 'Selected Map Marker Details',
    inspectSmartEr: 'Inspect Smart ER',
    dispatchResponders: 'Dispatch Responders',
    incidentId: 'Incident ID',
    status: 'Status',
    priorityTriage: 'Priority / Triage',
    assignedResponders: 'Assigned Responders',
    notesSummary: 'Notes Summary',
    noNotes: 'No notes provided.',
    volunteerId: 'Volunteer ID',
    availability: 'Availability',
    available: 'Available',
    unavailable: 'Unavailable',
    activeMission: 'Active Mission',
    standby: 'Standby',
    taskType: 'Task Type',
    skills: 'Skills',
    general: 'General',
    verification: 'Verification',
    verifiedLabel: 'Verified',
    pendingLabel: 'Pending',
    liveCongestion: 'Live Congestion',
    specialties: 'Specialties',
    resources: 'Resources',
    resourceType: 'Resource Type',
    verifiedYes: 'Yes',
    verifiedNo: 'No',
    callSign: 'Call Sign',
    opStatus: 'Operational Status',
    dispatchAria: 'Multi-Responder Dispatch Panel',
    dispatchTitle: 'Multi-Responder Smart Dispatch — Incident',
    dispatchSubPre: 'Assign 1–3 certified field responders aligned with Smart Dispatch scoring (',
    dispatchSubMid: '/3 active slots occupied,',
    dispatchSubPost: 'remaining).',
    syncDetail: 'Sync Detail',
    assignedRespondersTitle: 'Assigned Responders',
    maxActiveBadge: 'Max 3 Active',
    rankedCandidatesTitle: 'Smart Dispatch Ranked Candidates',
    selectedLabel: 'selected',
    loadingDetail: 'Loading incident detail and Smart Dispatch candidates…',
    colResponder: 'Responder',
    colTask: 'Task',
    colEta: 'ETA',
    noAssignedResponders: 'No field responders assigned to this incident yet.',
    noCandidates: "No verified available responders currently match this incident's required skills.",
    alreadyAssigned: 'Already assigned to this incident',
    activeMissionOn: 'Active mission on incident',
    taskRole: 'Task Role',
    customTaskOption: 'Custom Task Type…',
    customTaskLabel: 'Custom Task Type',
    customTaskPlaceholder: 'e.g., TRAUMA_STABILIZATION',
    dispatchNotes: 'Dispatch Notes (optional)',
    dispatchNotesPlaceholder: 'Equipment or staging instructions',
    maxAssignedMsg: 'Maximum 3 active responders already assigned.',
    selectUpToPre: 'Select up to',
    selectUpToPost: 'responder(s) to assign.',
    readyToAssignPre: 'Ready to assign',
    readyToAssignPost: 'responder(s):',
    assigning: 'Assigning…',
    assignSelectedBtn: 'Assign Selected Responders',
    unavailableStatusPre: 'Incident is in status',
    unavailableStatusPost: 'and cannot accept new responder assignments.',
    bloodSafetyDisclaimer:
      'Preliminary ABO/Rh compatibility estimate only. Formal crossmatch, infectious disease screening, and donor clearance remain with licensed blood-bank clinicians.',
    pharmacySafetyDisclaimer:
      'Pharmacy governance: no expired or unsealed medicine donations, no peer-to-peer prescription sharing, and mandatory pharmacist verification for Rx items.',
    labSafetyDisclaimer:
      'Non-diagnostic laboratory report display for coordination only. Clinician review is required for medical interpretation.',
    disasterDisclaimer:
      'Prototype mass-casualty coordination & START triage board only; does not replace civil defense or official emergency authorities (123 / 911).',
    smartErDisclaimer:
      'Smart ER is a multi-factor decision-support prototype only; final clinical destination decisions rest with EMS and receiving clinicians.',
    submit: 'Submit',
    cancel: 'Cancel',
    save: 'Save',
    approve: 'Approve',
    reject: 'Reject',
    confirm: 'Confirm',
    complete: 'Complete',
    dispatch: 'Dispatch',
    downloadFile: 'Download File',
    uploadFile: 'Upload Result File',
    noData: 'No records available.',
    loadingLabel: 'Loading…',
  },
  ar: {
    langGroupAria: 'مبدّل اللغة',
    langEn: 'EN',
    langAr: 'العربية',
    skipToMain: 'تخطي إلى المحتوى الرئيسي',
    heroBadge: 'SMART AID • مركز القيادة v2.1',
    heroBrandName: 'Smart Aid',
    heroBrandTeam: 'فريق FirstLine • الرعاية الصحية المتصلة',
    heroHeadlineLine1: 'المساعدة الصحيحة.',
    heroHeadlineLine2: 'في الوقت الصحيح.',
    heroCopy:
      'مركز قيادة موحّد يربط بلاغات الاستغاثة الفورية، والتوجيه الذكي للمستشفيات متعدد العوامل، و9 بوابات طبية متصلة.',
    pillar1Title: 'قياس فوري بين التطبيق ومركز القيادة',
    pillar1Sub: 'مزامنة فورية عبر STOMP WebSocket مع احتياطي REST لبلاغات الهاتف',
    pillar2Title: 'تقييم Smart ER متعدد العوامل',
    pillar2Sub: 'زمن الوصول، جاهزية المستشفى، التخصص والازدحام اللحظي',
    pillar3Title: 'شبكة رعاية متصلة بـ 9 أدوار',
    pillar3Sub: 'الإسعاف، المستشفيات، الصيدليات، بنوك الدم، المعامل والأطباء',
    authBrand: 'SMART AID • قيادة الطوارئ',
    authTitle: 'مركز قيادة الطوارئ',
    authSub: 'سجّل الدخول ببيانات المشغّل للوصول إلى التوجيه المباشر وبوابات الرعاية الصحية.',
    emailLabel: 'البريد الإلكتروني للمشغّل',
    passwordLabel: 'كلمة المرور',
    passwordPlaceholder: 'أدخل كلمة مرور المشغّل',
    showPass: 'إظهار',
    hidePass: 'إخفاء',
    showPassAria: 'إظهار كلمة المرور',
    hidePassAria: 'إخفاء كلمة المرور',
    authenticating: 'جارٍ التحقق...',
    enterCommandCenter: 'دخول مركز القيادة',
    sandboxTitle: 'عرض تجريبي • أدوار البيئة المحلية (9 أدوار)',
    sandboxPill: '9 بوابات صلاحيات',
    roleAdmin: 'مدير النظام / ECC',
    roleEms: 'الإسعاف',
    roleHospital: 'المستشفى',
    rolePharmacist: 'الصيدلي',
    roleBloodBank: 'بنك الدم',
    roleLab: 'فني المعمل',
    roleDoctor: 'الطبيب',
    roleVolunteer: 'المتطوع',
    roleUser: 'المواطن',
    sidebarTitle: 'SMART AID',
    sidebarSub: 'مركز القيادة v2.1',
    menuToggleAria: 'فتح أو إغلاق قائمة التنقل',
    liveSync: 'مزامنة مباشرة • 5ث',
    syncPaused: 'المزامنة متوقفة',
    stompLive: 'اتصال مباشر • WS',
    stompReconnecting: 'إعادة الاتصال الفوري…',
    stompOffline: 'WS منقطع • تحديث احتياطي',
    on: 'مفعّل',
    off: 'متوقف',
    opsSection: 'العمليات',
    portalsSection: 'البوابات الطبية',
    govSection: 'الحوكمة والتحليلات',
    navOverview: 'القيادة المباشرة والاستغاثة',
    navCitizen: 'بوابة المواطن',
    navVolunteer: 'المتطوع الميداني',
    navEms: 'عمليات الإسعاف',
    navMap: 'الخريطة المكانية',
    navDisaster: 'وضع الكوارث والفرز',
    navHospitals: 'بوابة المستشفى',
    navDoctor: 'بوابة الطبيب',
    navPharmacy: 'بوابة الصيدلية',
    navBloodBank: 'بوابة بنك الدم',
    navLab: 'بوابة المعمل',
    navProviders: 'المعامل والخدمات الطبية',
    navAdmin: 'الإدارة واعتماد المنشآت',
    navAnalytics: 'تحليلات الطوارئ الذكية',
    navNotifications: 'الإشعارات',
    lastSyncLabel: 'آخر مزامنة:',
    signOut: 'تسجيل الخروج',
    headerEyebrow: 'SMART AID • مركز القيادة',
    demoChip: 'تجريبي • بيئة محلية (LOCAL_SANDBOX)',
    pageTitles: {
      overview: 'مركز عمليات الطوارئ — تدفق البلاغات المباشر',
      citizen: 'بوابة المواطن — الاستغاثة والرعاية الصحية المتصلة',
      volunteer: 'لوحة المتطوع الميداني — المهام القريبة والاستجابة',
      ems: 'عمليات الإسعاف — التوجيه المباشر والأسطول والتسليم',
      map: 'الخريطة المكانية التفاعلية على مستوى الشوارع',
      disaster: 'وضع الكوارث الجماعية وفرز START الميداني',
      hospitals: 'بوابة المستشفى — الحالات الواردة وسعة الطوارئ',
      doctor: 'بوابة الطبيب — المناوبة والحالات والمواعيد',
      pharmacy: 'بوابة الصيدلية الذكية — الدليل والوصفات والتبرعات',
      bloodbank: 'بوابة بنك الدم الذكي — المخزون والطلبات والمتبرعون',
      laboratory: 'بوابة معمل التحاليل — الفحوصات والنتائج والتقارير',
      providers: 'معامل التحاليل والخدمات الطبية',
      admin: 'إدارة النظام واعتماد المنشآت وسجل التدقيق',
      analytics: 'مقارنات الأبحاث وتحليلات Smart ER',
      notifications: 'مركز الإشعارات الموحّد وتفضيلات التنبيه',
    },
    pageSubtitle: 'تتزامن جميع الطلبات المرسلة من تطبيق Smart Aid مباشرة مع لوحة العمليات هذه.',
    refreshNow: 'تحديث الآن',
    dismissAria: 'إغلاق الإشعار',
    backendOfflineBanner: 'الخادم غير متصل: خادم Spring Boot غير متاح. جميع سجلات قاعدة البيانات محفوظة بأمان في PostgreSQL؛ جارٍ إعادة المحاولة.',
    sessionExpiredBanner: 'انتهت صلاحية الجلسة. يرجى تسجيل الدخول مرة أخرى للمتابعة.',
    accessDeniedBanner: 'الوصول مقيّد: دورك الحالي لا يسمح بعرض هذه البوابة.',
    retrySync: 'إعادة المزامنة',
    notifBellAria: 'فتح درج الإشعارات',
    notifTitle: 'الإشعارات',
    notifUnreadOnly: 'غير المقروءة فقط',
    notifAllCategories: 'كل التصنيفات',
    notifMarkAllRead: 'تحديد الكل كمقروء',
    notifEmpty: 'لا توجد إشعارات في هذا العرض.',
    notifOpenTarget: 'فتح',
    notifMarkRead: 'تحديد كمقروء',
    notifSoundOn: 'نغمة التنبيه: مفعّلة',
    notifSoundOff: 'نغمة التنبيه: مكتومة',
    notifBrowserAsk: 'تفعيل تنبيهات المتصفح',
    notifBrowserGranted: 'تنبيهات المتصفح مفعّلة',
    notifBrowserDenied: 'تنبيهات المتصفح محظورة',
    notifPrefsTitle: 'تفضيلات التنبيهات والقنوات',
    notifSavePrefs: 'حفظ التفضيلات',
    sosLiveAlertTitle: 'تنبيه استغاثة طارئ مباشر',
    sosViewIncident: 'فتح الحالة',
    kpiActiveSos: 'بلاغات الاستغاثة النشطة',
    kpiCriticalPriority: 'أولوية حرجة:',
    kpiHospitals: 'المستشفيات المعتمدة',
    kpiSmartErReady: 'جاهزة للتقييم متعدد العوامل',
    kpiFleetAeds: 'وحدات الإسعاف وأجهزة الصدمات',
    kpiFleetMeta: 'سيارات إسعاف / أجهزة AED معتمدة',
    kpiCareQueue: 'طابور الرعاية المتصلة',
    kpiCareMeta: 'طلبات • دم • تسليم طبي',
    queueTitle: 'قائمة بلاغات الطوارئ المباشرة (التطبيق ← مركز القيادة)',
    queueSub: 'تظهر بلاغات الاستغاثة المرسلة من المواطنين فوراً أدناه.',
    filterIncidentsPlaceholder: 'تصفية حسب النوع أو الحالة أو الأولوية...',
    activeCountSuffix: 'نشط',
    noIncidentsMsg: 'لا توجد بلاغات نشطة مطابقة حالياً (أو سجّل الدخول كـ EMS / Admin).',
    btnSmartEr: 'توصية Smart ER',
    btnResponders: 'المستجيبون',
    btnAssignEms: 'تعيين الإسعاف',
    btnDetails: 'التفاصيل والأسطول',
    smartErPanelTitle: 'توصيات Smart ER متعددة العوامل للمستشفيات — بلاغ',
    close: 'إغلاق',
    fleetTitle: 'قياس أسطول الإسعاف وأجهزة AED',
    fleetSub: 'وحدات الاستجابة المسجلة والمتزامنة عبر المنصة.',
    noAmbulancesMsg: 'لا توجد وحدات إسعاف محمّلة.',
    colIncidentId: 'معرّف البلاغ',
    colType: 'النوع',
    colPriority: 'الأولوية',
    colStatus: 'الحالة',
    colCoords: 'الإحداثيات',
    colCreated: 'وقت الإنشاء',
    colActions: 'الإجراءات',
    colCallSign: 'رمز النداء',
    colOpStatus: 'الحالة التشغيلية',
    colLocation: 'الموقع',
    colHospital: 'المستشفى',
    colLastVerified: 'آخر تحقق',
    colCongestionPresets: 'مقياس الازدحام والضبط السريع',
    colAction: 'الإجراء',
    colIncident: 'البلاغ',
    colTriageSummary: 'ملخص الفرز',
    colVitalSigns: 'العلامات الحيوية',
    colInterventions: 'التدخلات',
    colOrderId: 'معرّف الطلب',
    colMedicine: 'الدواء',
    colPatient: 'المريض',
    colQty: 'الكمية',
    colFulfillment: 'طريقة التسليم',
    colAddress: 'العنوان',
    colTrackingCode: 'رمز التتبع',
    colCourier: 'المندوب',
    colEtaCol: 'الوقت المتوقع',
    colDestination: 'الوجهة',
    colBloodGroup: 'فصيلة الدم',
    colUnits: 'الوحدات',
    colUrgency: 'الاستعجال',
    colAppointmentId: 'الموعد',
    colScheduled: 'الموعد المجدول',
    colResultSummary: 'ملخص النتيجة',
    colBookingId: 'معرّف الحجز',
    colComplaint: 'الشكوى الرئيسية',
    colName: 'الاسم',
    colEmail: 'البريد الإلكتروني',
    colAssignedRoles: 'الأدوار المعينة',
    colResponderName: 'المستجيب',
    colVerified: 'الاعتماد',
    colAvailability: 'التوفر',
    colEntity: 'الكيان',
    colTimestamp: 'الطابع الزمني',
    colTraceId: 'معرّف التتبع',
    hospTitle: 'التحكم الفوري في سعة وازدحام المستشفيات',
    hospSub: 'تحديثات طاقم المستشفى والإسعاف والإدارة تحدّث ترتيب Smart ER فوراً.',
    verified: 'معتمد',
    unverified: 'غير معتمد',
    demoSandbox: 'تجريبي • SANDBOX',
    liveCongestionLabel: 'مباشر:',
    edited: 'معدّل',
    saveCapacity: 'حفظ السعة',
    reset: 'إعادة تعيين',
    noHospitalsMsg: 'لا توجد مستشفيات متاحة.',
    handoverTitle: 'عمليات التسليم الطبي المعلقة من الإسعاف للمستشفى',
    handoverSub: 'ملخصات سريرية مهيكلة بانتظار تأكيد استقبال الطوارئ.',
    ackReceipt: 'تأكيد الاستلام',
    noHandoversMsg: 'لا توجد عمليات تسليم معلقة بانتظار تأكيد المستشفى.',
    demoBaseline: 'خط أساس تجريبي',
    dbComputed: 'محسوب من قاعدة البيانات',
    avgResponse: 'متوسط الاستجابة:',
    volAcceptance: 'قبول المتطوعين:',
    minUnit: 'دقيقة',
    smartErMeanScore: 'متوسط نتيجة Smart ER',
    nearestBaseline: 'خط أساس الأقرب مسافةً',
    randomBaseline: 'خط أساس عشوائي ببذرة ثابتة',
    totalIncidents: 'إجمالي البلاغات المسجلة',
    resolvedLabel: 'مُعالَج:',
    strategyCompTitle: 'ملخص المقارنة التجريبية للاستراتيجيات',
    strategyReqMsg: 'تتطلب مقارنة استراتيجيات Smart ER صلاحيات منسق الإسعاف أو مدير النظام.',
    roleScopedNotice:
      'عرض مقيّد بالدور: محاكاة معايير Smart ER التفصيلية متاحة لمنسقي الإسعاف والإدارة. تظل مقاييس النظرة العامة وشفافية المحاكاة ظاهرة أدناه.',
    sandboxSectionTitle: 'شفافية المحاكاة والمحوّلات الخارجية (R5)',
    sandboxSectionSub: 'إفصاح صريح عن المحوّلات المحاكاة/التقديرية في هذه البيئة الأولية.',
    adaptersLabel: 'محوّلات',
    noAdaptersMsg: 'لم يتم تحميل حالات المحوّلات بعد.',
    mapTitle: 'الخريطة المكانية المباشرة للعمليات (حسب الصلاحيات)',
    mapSubPrefix: 'خريطة OpenStreetMap على مستوى الشوارع وإسقاط القاهرة الاحتياطي عبر',
    mapScopeLabel: 'النطاق:',
    mapUpdatedLabel: 'تحديث',
    syncMap: 'مزامنة الخريطة',
    syncingMap: 'جارٍ المزامنة…',
    resetFilters: 'إعادة تعيين الفلاتر',
    r5NoticeLabel: 'إشعار النموذج الأولي (R5):',
    priorityLabel: 'الأولوية',
    allPriorities: 'كل الأولويات',
    statusLabel: 'حالة البلاغ',
    allActiveStatus: 'كل الحالات النشطة',
    typeLabel: 'نوع الطوارئ',
    allTypes: 'كل الأنواع',
    layerGroupAria: 'طبقات عناصر الخريطة',
    layerIncidents: 'البلاغات',
    layerResponders: 'المستجيبون',
    layerHospitals: 'المستشفيات',
    layerAeds: 'أجهزة الصدمات',
    layerAmbulances: 'الإسعاف',
    layerPharmacies: 'الصيدليات',
    layerBloodBanks: 'بنوك الدم',
    layerLabs: 'المعامل',
    layerProviders: 'الأطباء',
    layerRoutes: 'المسارات',
    toolbarAria: 'أدوات التحكم في عرض الخريطة',
    zoomInAria: 'تكبير',
    zoomOutAria: 'تصغير',
    fitAll: 'احتواء الكل',
    cairoCenter: 'القاهرة',
    mapRegionAria: 'لوحة الخريطة المكانية التفاعلية',
    svgCanvasAria: 'خريطة Smart Aid المكانية التفاعلية للقاهرة',
    mapModeStreet: 'خريطة شوارع OpenStreetMap',
    mapModeFallback: 'إسقاط الإحداثيات الاحتياطي',
    mapToggleFallback: 'العرض الاحتياطي',
    mapToggleStreet: 'خريطة الشوارع',
    mapLocateMe: 'موقعي الحالي',
    mapGeoDenied: 'تم رفض إذن الموقع أو تعذر تحديده في المتصفح.',
    mapRouteCompute: 'تقدير المسار',
    mapRouteClear: 'مسح المسار',
    mapRouteDisclaimer: 'مسار تقديري للنموذج الأولي فقط؛ لا يتضمن حركة مرور لحظية أو ضمان وقت وصول.',
    legendIncident: 'بلاغ (معيّن)',
    legendResponder: 'مستجيب (دائرة)',
    legendHospital: 'مستشفى (صليب)',
    legendAed: 'جهاز صدمات (مثلث)',
    legendAmbulance: 'إسعاف (سداسي)',
    legendPharmacy: 'صيدلية',
    legendBloodBank: 'بنك دم',
    legendLab: 'معمل تحاليل',
    legendProvider: 'طبيب / عيادة',
    omittedGpsSuffix: 'وحدة بدون إحداثيات GPS مستبعدة',
    drawerAria: 'تفاصيل العنصر المحدد على الخريطة',
    inspectSmartEr: 'فحص Smart ER',
    dispatchResponders: 'توجيه المستجيبين',
    incidentId: 'معرّف البلاغ',
    status: 'الحالة',
    priorityTriage: 'الأولوية / الفرز',
    assignedResponders: 'المستجيبون المعينون',
    notesSummary: 'ملخص الملاحظات',
    noNotes: 'لا توجد ملاحظات.',
    volunteerId: 'معرّف المتطوع',
    availability: 'التوفر',
    available: 'متاح',
    unavailable: 'غير متاح',
    activeMission: 'المهمة النشطة',
    standby: 'في الانتظار',
    taskType: 'نوع المهمة',
    skills: 'المهارات',
    general: 'عام',
    verification: 'الاعتماد',
    verifiedLabel: 'معتمد',
    pendingLabel: 'قيد المراجعة',
    liveCongestion: 'الازدحام اللحظي',
    specialties: 'التخصصات',
    resources: 'الموارد',
    resourceType: 'نوع المورد',
    verifiedYes: 'نعم',
    verifiedNo: 'لا',
    callSign: 'رمز النداء',
    opStatus: 'الحالة التشغيلية',
    dispatchAria: 'لوحة التوجيه الذكي متعدد المستجيبين',
    dispatchTitle: 'التوجيه الذكي متعدد المستجيبين — بلاغ',
    dispatchSubPre: 'تعيين 1–3 مستجيبين ميدانيين معتمدين وفق تقييم Smart Dispatch (',
    dispatchSubMid: '/3 خانات نشطة مشغولة،',
    dispatchSubPost: 'متبقية).',
    syncDetail: 'تحديث التفاصيل',
    assignedRespondersTitle: 'المستجيبون المعينون',
    maxActiveBadge: 'الحد الأقصى 3 نشطين',
    rankedCandidatesTitle: 'المرشحون المرتّبون للتوجيه الذكي',
    selectedLabel: 'محدد',
    loadingDetail: 'جارٍ تحميل تفاصيل البلاغ والمرشحين…',
    colResponder: 'المستجيب',
    colTask: 'المهمة',
    colEta: 'الوقت المتوقع',
    noAssignedResponders: 'لم يتم تعيين مستجيبين ميدانيين لهذا البلاغ بعد.',
    noCandidates: 'لا يوجد مستجيبون متاحون ومعتمدون يطابقون المهارات المطلوبة حالياً.',
    alreadyAssigned: 'معيّن بالفعل لهذا البلاغ',
    activeMissionOn: 'لديه مهمة نشطة في البلاغ',
    taskRole: 'دور المهمة',
    customTaskOption: 'نوع مهمة مخصص…',
    customTaskLabel: 'نوع المهمة المخصص',
    customTaskPlaceholder: 'مثال: TRAUMA_STABILIZATION',
    dispatchNotes: 'ملاحظات التوجيه (اختياري)',
    dispatchNotesPlaceholder: 'تعليمات المعدات أو التمركز',
    maxAssignedMsg: 'تم تعيين الحد الأقصى (3 مستجيبين نشطين) بالفعل.',
    selectUpToPre: 'اختر حتى',
    selectUpToPost: 'مستجيب/مستجيبين للتعيين.',
    readyToAssignPre: 'جاهز لتعيين',
    readyToAssignPost: 'مستجيب/مستجيبين:',
    assigning: 'جارٍ التعيين…',
    assignSelectedBtn: 'تعيين المستجيبين المحددين',
    unavailableStatusPre: 'البلاغ في حالة',
    unavailableStatusPost: 'ولا يمكنه قبول تعيينات جديدة.',
    bloodSafetyDisclaimer:
      'تقدير مبدئي لتوافق فصائل ABO/Rh فقط. يظل فحص التطابق الرسمي وفحص الأمراض المعدية واعتماد المتبرع مسؤولية أطباء بنك الدم المرخصين.',
    pharmacySafetyDisclaimer:
      'حوكمة الصيدلية: يُحظر قبول الأدوية منتهية الصلاحية أو المفتوحة، ويُمنع التداول المباشر لأدوية الوصفات بين الأفراد، مع إلزامية مراجعة الصيدلي.',
    labSafetyDisclaimer:
      'عرض نتائج مخبرية غير تشخيصي للتنسيق الأولي فقط. تجب مراجعة الطبيب المختص للتفسير السريري.',
    disasterDisclaimer:
      'لوحة تنسيق الكوارث وفرز START الأولي للنموذج التجريبي فقط؛ ولا تغني عن الدفاع المدني أو أرقام الطوارئ الرسمية (123 / 911).',
    smartErDisclaimer:
      'نظام Smart ER لدعم القرار فقط؛ القرار النهائي لوجهة المريض يظل بيد فريق الإسعاف والأطباء المستقبلين.',
    submit: 'إرسال',
    cancel: 'إلغاء',
    save: 'حفظ',
    approve: 'اعتماد',
    reject: 'رفض',
    confirm: 'تأكيد',
    complete: 'إكمال',
    dispatch: 'إرسال',
    downloadFile: 'تنزيل الملف',
    uploadFile: 'رفع ملف النتيجة',
    noData: 'لا توجد سجلات متاحة.',
    loadingLabel: 'جارٍ التحميل…',
  },
};
