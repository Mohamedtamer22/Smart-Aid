import { AppLang } from './ecc.models';

export interface EccStrings {
  langGroupAria: string;
  langEn: string;
  langAr: string;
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
  liveSync: string;
  syncPaused: string;
  on: string;
  off: string;
  opsSection: string;
  govSection: string;
  navOverview: string;
  navMap: string;
  navHospitals: string;
  navPharmacy: string;
  navBloodBank: string;
  navProviders: string;
  navAdmin: string;
  navAnalytics: string;
  lastSyncLabel: string;
  signOut: string;
  headerEyebrow: string;
  demoChip: string;
  pageTitles: {
    overview: string;
    map: string;
    hospitals: string;
    pharmacy: string;
    bloodbank: string;
    providers: string;
    admin: string;
    analytics: string;
  };
  pageSubtitle: string;
  refreshNow: string;
  dismissAria: string;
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
  smartErPanelTitle: string;
  close: string;
  fleetTitle: string;
  fleetSub: string;
  noAmbulancesMsg: string;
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
  toolbarAria: string;
  zoomInAria: string;
  zoomOutAria: string;
  fitAll: string;
  cairoCenter: string;
  mapRegionAria: string;
  svgCanvasAria: string;
  legendIncident: string;
  legendResponder: string;
  legendHospital: string;
  legendAed: string;
  legendAmbulance: string;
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
  colStatus: string;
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
}

export const ECC_I18N: Record<AppLang, EccStrings> = {
  en: {
    langGroupAria: 'Language switcher',
    langEn: 'EN',
    langAr: 'العربية',
    heroBadge: 'SMART AID • ECC v2.1',
    heroBrandName: 'Smart Aid',
    heroBrandTeam: 'Team FirstLine • Connected Healthcare',
    heroHeadlineLine1: 'The Right Help.',
    heroHeadlineLine2: 'At the Right Time.',
    heroCopy:
      'Unified command center bridging real-time citizen SOS dispatches, Smart ER multi-factor hospital routing, and 9 connected medical portals.',
    pillar1Title: 'Live Mobile-to-ECC Telemetry',
    pillar1Sub: '5-second real-time queue synchronization with APK dispatches',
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
    liveSync: 'LIVE SYNC • 5s',
    syncPaused: 'SYNC PAUSED',
    on: 'ON',
    off: 'OFF',
    opsSection: 'OPERATIONS',
    govSection: 'GOVERNANCE & INSIGHTS',
    navOverview: 'Live Command & SOS',
    navMap: 'Spatial Map',
    navHospitals: 'Hospitals & Handovers',
    navPharmacy: 'Pharmacy & Delivery',
    navBloodBank: 'Smart Blood Bank',
    navProviders: 'Labs & Care Services',
    navAdmin: 'Users, Vols & Audit',
    navAnalytics: 'Smart ER Analytics',
    lastSyncLabel: 'Last sync:',
    signOut: 'Sign Out',
    headerEyebrow: 'SMART AID ECC',
    demoChip: 'DEMO • LOCAL_SANDBOX',
    pageTitles: {
      overview: 'Emergency Operations Center — Live Incident Feed',
      map: 'Interactive Spatial Operations Map (Cairo Sandbox)',
      hospitals: 'Hospital Capacity & EMS Medical Handovers',
      pharmacy: 'Smart Pharmacy Orders & Medical Delivery',
      bloodbank: 'Smart Blood Bank Stock & Urgent Requests',
      providers: 'Diagnostic Labs & Medical Services',
      admin: 'System Administration, Volunteers & Security Audit',
      analytics: 'Smart ER Research Benchmark & Analytics',
    },
    pageSubtitle:
      'All requests submitted from the Smart Aid Mobile APK synchronize directly with this operational console.',
    refreshNow: 'Refresh Now',
    dismissAria: 'Dismiss notification',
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
    smartErPanelTitle: 'Smart ER Multi-Factor Hospital Recommendations — Incident',
    close: 'Close',
    fleetTitle: 'Ambulance Fleet Telemetry & AED Units',
    fleetSub: 'Registered emergency response units synchronized across the platform.',
    noAmbulancesMsg: 'No ambulance units loaded.',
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
    mapSubPrefix: 'Self-contained Cairo coordinate projection consuming',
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
    toolbarAria: 'Map Viewport Controls',
    zoomInAria: 'Zoom in',
    zoomOutAria: 'Zoom out',
    fitAll: 'Fit All',
    cairoCenter: 'Cairo',
    mapRegionAria: 'Interactive Spatial Map Canvas',
    svgCanvasAria: 'Interactive Smart Aid Cairo Spatial Map',
    legendIncident: 'Incident (Diamond)',
    legendResponder: 'Responder (Circle)',
    legendHospital: 'Hospital (Cross)',
    legendAed: 'AED (Triangle)',
    legendAmbulance: 'Ambulance (Hexagon)',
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
    colStatus: 'Status',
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
  },
  ar: {
    langGroupAria: 'مبدّل اللغة',
    langEn: 'EN',
    langAr: 'العربية',
    heroBadge: 'SMART AID • مركز القيادة v2.1',
    heroBrandName: 'Smart Aid',
    heroBrandTeam: 'فريق FirstLine • الرعاية الصحية المتصلة',
    heroHeadlineLine1: 'المساعدة الصحيحة.',
    heroHeadlineLine2: 'في الوقت الصحيح.',
    heroCopy:
      'مركز قيادة موحّد يربط بلاغات الاستغاثة الفورية، والتوجيه الذكي للمستشفيات متعدد العوامل، و9 بوابات طبية متصلة.',
    pillar1Title: 'قياس فوري بين التطبيق ومركز القيادة',
    pillar1Sub: 'مزامنة لحظية كل 5 ثوانٍ مع بلاغات تطبيق الهاتف',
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
    liveSync: 'مزامنة مباشرة • 5ث',
    syncPaused: 'المزامنة متوقفة',
    on: 'مفعّل',
    off: 'متوقف',
    opsSection: 'العمليات',
    govSection: 'الحوكمة والتحليلات',
    navOverview: 'القيادة المباشرة والاستغاثة',
    navMap: 'الخريطة المكانية',
    navHospitals: 'المستشفيات والتسليم الطبي',
    navPharmacy: 'الصيدلية والتوصيل',
    navBloodBank: 'بنك الدم الذكي',
    navProviders: 'المعامل والخدمات الطبية',
    navAdmin: 'المستخدمون والمتطوعون والتدقيق',
    navAnalytics: 'تحليلات الطوارئ الذكية',
    lastSyncLabel: 'آخر مزامنة:',
    signOut: 'تسجيل الخروج',
    headerEyebrow: 'SMART AID • مركز القيادة',
    demoChip: 'تجريبي • بيئة محلية (LOCAL_SANDBOX)',
    pageTitles: {
      overview: 'مركز عمليات الطوارئ — تدفق البلاغات المباشر',
      map: 'الخريطة المكانية التفاعلية للعمليات (بيئة القاهرة التجريبية)',
      hospitals: 'سعة المستشفيات والتسليم الطبي للإسعاف',
      pharmacy: 'طلبات الصيدلية الذكية والتوصيل الطبي',
      bloodbank: 'مخزون بنك الدم الذكي والطلبات العاجلة',
      providers: 'معامل التحاليل والخدمات الطبية',
      admin: 'إدارة النظام والمتطوعين وسجل التدقيق الأمني',
      analytics: 'مقارنات الأبحاث وتحليلات Smart ER',
    },
    pageSubtitle: 'تتزامن جميع الطلبات المرسلة من تطبيق Smart Aid مباشرة مع لوحة العمليات هذه.',
    refreshNow: 'تحديث الآن',
    dismissAria: 'إغلاق الإشعار',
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
    smartErPanelTitle: 'توصيات Smart ER متعددة العوامل للمستشفيات — بلاغ',
    close: 'إغلاق',
    fleetTitle: 'قياس أسطول الإسعاف وأجهزة AED',
    fleetSub: 'وحدات الاستجابة المسجلة والمتزامنة عبر المنصة.',
    noAmbulancesMsg: 'لا توجد وحدات إسعاف محمّلة.',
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
    mapSubPrefix: 'إسقاط إحداثيات القاهرة الذاتي عبر',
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
    toolbarAria: 'أدوات التحكم في عرض الخريطة',
    zoomInAria: 'تكبير',
    zoomOutAria: 'تصغير',
    fitAll: 'احتواء الكل',
    cairoCenter: 'القاهرة',
    mapRegionAria: 'لوحة الخريطة المكانية التفاعلية',
    svgCanvasAria: 'خريطة Smart Aid المكانية التفاعلية للقاهرة',
    legendIncident: 'بلاغ (معيّن)',
    legendResponder: 'مستجيب (دائرة)',
    legendHospital: 'مستشفى (صليب)',
    legendAed: 'جهاز صدمات (مثلث)',
    legendAmbulance: 'إسعاف (سداسي)',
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
    colStatus: 'الحالة',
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
  },
};
