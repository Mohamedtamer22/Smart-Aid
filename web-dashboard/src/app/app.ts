import { Component, HostListener, computed, signal, OnInit, OnDestroy } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { forkJoin, Subscription } from 'rxjs';
import { AuthService } from './core/auth.service';
import { AppStateService } from './core/app-state.service';
import { EccApiService } from './core/ecc-api.service';
import {
  AnalyticsOverview,
  AppLang,
  DEFAULT_MAP_FILTERS,
  DispatchRecommendation,
  EmsIncidentDetail,
  HospitalItem,
  MapFeedResponse,
  MapFilterState,
  MapResponderMarker,
  NotificationItem,
  R5_PROTOTYPE_DISCLAIMER,
  R5_PROTOTYPE_DISCLAIMER_AR,
  ResearchReport,
  ResponderAssignmentItem,
  SandboxAdapterStatus,
  SmartErRecommendation,
  parseApiErrorMessage,
} from './core/ecc.models';
import { ECC_I18N } from './core/i18n';
import { SpatialMapComponent } from './components/spatial-map/spatial-map.component';
import { ResponderDispatchPanelComponent } from './components/responder-dispatch/responder-dispatch-panel.component';
import { NotificationDrawerComponent } from './components/notification-drawer/notification-drawer.component';
import { NotificationCenterService } from './core/notification-center.service';
import { RealtimeService } from './core/realtime.service';

export type PortalTab =
  | 'overview'
  | 'map'
  | 'hospitals'
  | 'pharmacy'
  | 'bloodbank'
  | 'providers'
  | 'admin'
  | 'analytics';

@Component({
  selector: 'app-root',
  imports: [
    CommonModule,
    FormsModule,
    SpatialMapComponent,
    ResponderDispatchPanelComponent,
    NotificationDrawerComponent,
  ],
  templateUrl: './app.html',
  styleUrl: './app.css',
})
export class App implements OnInit, OnDestroy {
  private readonly langStorageKey = 'smartaid_web_lang';
  readonly lang = signal<AppLang>(this.loadInitialLang());
  readonly t = computed(() => ECC_I18N[this.lang()]);
  readonly r5Disclaimer = computed(() =>
    this.lang() === 'ar' ? R5_PROTOTYPE_DISCLAIMER_AR : R5_PROTOTYPE_DISCLAIMER,
  );

  email = 'demo.admin@smartaid.local';
  password = '';
  showPassword = signal<boolean>(false);
  loginError = signal<string | null>(null);
  statusBanner = signal<string | null>(null);
  bannerTone = signal<'success' | 'error' | 'info'>('success');
  loading = signal<boolean>(false);
  refreshing = signal<boolean>(false);
  activeTab = signal<PortalTab>('overview');
  autoRefresh = signal<boolean>(true);
  lastSyncedAt = signal<string>('—');
  incidentFilter = signal<string>('');
  userFilter = signal<string>('');

  // Core ECC & Admin State
  overview = signal<Record<string, unknown> | null>(null);
  emsDashboard = signal<Record<string, unknown> | null>(null);
  liveIncidents = signal<Array<Record<string, unknown>>>([]);
  selectedIncidentId = signal<string | null>(null);
  smartErResults = signal<SmartErRecommendation[]>([]);

  // Multi-Responder Dispatch State (M3)
  dispatchIncidentId = signal<string | null>(null);
  dispatchDetail = signal<EmsIncidentDetail | null>(null);
  dispatchRecommendations = signal<DispatchRecommendation[]>([]);
  dispatchLoading = signal<boolean>(false);
  dispatchSubmitting = signal<boolean>(false);
  dispatchError = signal<string | null>(null);

  // Spatial Map State (M3)
  mapFeed = signal<MapFeedResponse | null>(null);
  mapFilters = signal<MapFilterState>({ ...DEFAULT_MAP_FILTERS });
  mapLoading = signal<boolean>(false);
  responderDirectory = signal<MapResponderMarker[]>([]);

  // Resources & Healthcare State
  hospitals = signal<HospitalItem[]>([]);
  ambulances = signal<Array<Record<string, unknown>>>([]);
  aeds = signal<Array<Record<string, unknown>>>([]);
  pharmacies = signal<Array<Record<string, unknown>>>([]);
  pendingOrders = signal<Array<Record<string, unknown>>>([]);
  deliveries = signal<Array<Record<string, unknown>>>([]);
  bloodBanks = signal<Array<Record<string, unknown>>>([]);
  bloodInventory = signal<Array<Record<string, unknown>>>([]);
  bloodRequests = signal<Array<Record<string, unknown>>>([]);
  laboratories = signal<Array<Record<string, unknown>>>([]);
  labAppointments = signal<Array<Record<string, unknown>>>([]);
  providers = signal<Array<Record<string, unknown>>>([]);
  providerAppointments = signal<Array<Record<string, unknown>>>([]);
  handovers = signal<Array<Record<string, unknown>>>([]);

  // Admin Governance, Analytics & Sandbox Transparency State
  users = signal<Array<Record<string, unknown>>>([]);
  volunteers = signal<Array<Record<string, unknown>>>([]);
  auditLogs = signal<Array<Record<string, unknown>>>([]);
  analytics = signal<AnalyticsOverview | null>(null);
  researchReport = signal<ResearchReport | null>(null);
  sandboxAdapters = signal<SandboxAdapterStatus[]>([]);

  filteredIncidents = computed(() => {
    const q = this.incidentFilter().trim().toLowerCase();
    const list = this.liveIncidents();
    if (!q) return list;
    return list.filter((inc) => {
      const text = `${inc['id'] ?? ''} ${inc['emergencyType'] ?? ''} ${inc['priority'] ?? ''} ${inc['status'] ?? ''}`.toLowerCase();
      return text.includes(q);
    });
  });

  filteredUsers = computed(() => {
    const q = this.userFilter().trim().toLowerCase();
    const list = this.users();
    if (!q) return list;
    return list.filter((u) => {
      const roles = Array.isArray(u['roles']) ? (u['roles'] as string[]).join(' ') : '';
      const text = `${u['displayName'] ?? ''} ${u['email'] ?? ''} ${roles}`.toLowerCase();
      return text.includes(q);
    });
  });

  totalMapMarkers = computed(() => {
    const f = this.mapFeed();
    if (!f) return 0;
    return (
      f.incidents.length +
      f.responders.length +
      f.hospitals.length +
      f.aeds.length +
      f.ambulances.length
    );
  });

  selectedDispatchIncidentMeta = computed(() => {
    const targetId = this.dispatchIncidentId();
    if (!targetId) return null;
    const match = this.liveIncidents().find((inc) => String(inc['id'] ?? '') === targetId);
    if (!match) return null;
    return {
      emergencyType: String(match['emergencyType'] ?? ''),
      priority: String(match['priority'] ?? ''),
      status: String(match['status'] ?? ''),
    };
  });

  selectedCongestion: Record<string, number> = {};
  readonly dirtyCongestionIds = new Set<string>();
  private pollTimer: ReturnType<typeof setInterval> | null = null;
  private lastDispatchTriggerEl: HTMLElement | null = null;
  private readonly realtimeSubscriptions = new Subscription();
  private realtimeLifecycleStarted = false;

  constructor(
    public readonly auth: AuthService,
    private readonly api: EccApiService,
    public readonly appState: AppStateService,
    private readonly notificationCenter: NotificationCenterService,
    private readonly realtime: RealtimeService,
  ) {
    this.applyDocumentLang(this.lang());
    this.appState.setLang(this.lang());
  }

  ngOnInit(): void {
    this.applyDocumentLang(this.lang());
    if (this.auth.isAuthenticated()) {
      this.activeTab.set(this.defaultTabForRoles(this.auth.roles()));
      this.refreshAll();
      this.startRealtimeLifecycle();
      this.startPolling();
    }
  }

  @HostListener('document:keydown.escape')
  onDocumentEscape(): void {
    if (this.dispatchIncidentId()) {
      this.closeResponderDispatch();
    }
  }

  setLang(next: AppLang): void {
    this.lang.set(next);
    this.appState.setLang(next);
    try {
      if (typeof localStorage !== 'undefined') {
        localStorage.setItem(this.langStorageKey, next);
      }
    } catch {
      // Ignore storage SecurityError in restricted browser contexts.
    }
    this.applyDocumentLang(next);
  }

  private loadInitialLang(): AppLang {
    try {
      if (typeof localStorage !== 'undefined') {
        const stored = localStorage.getItem(this.langStorageKey);
        if (stored === 'ar' || stored === 'en') {
          return stored;
        }
      }
    } catch {
      // Ignore storage access errors.
    }
    return 'en';
  }

  private applyDocumentLang(lang: AppLang): void {
    if (typeof document !== 'undefined' && document.documentElement) {
      document.documentElement.lang = lang;
      document.documentElement.dir = lang === 'ar' ? 'rtl' : 'ltr';
    }
  }

  defaultTabForRoles(roles: string[]): PortalTab {
    if (roles.includes('ADMIN') || roles.includes('EMS')) return 'overview';
    if (roles.includes('HOSPITAL')) return 'hospitals';
    if (roles.includes('PHARMACIST')) return 'pharmacy';
    if (roles.includes('BLOOD_BANK_STAFF')) return 'bloodbank';
    if (roles.includes('LAB_STAFF') || roles.includes('DOCTOR')) return 'providers';
    return 'overview';
  }

  showBanner(message: string, tone: 'success' | 'error' | 'info' = 'success'): void {
    this.bannerTone.set(tone);
    this.statusBanner.set(message);
  }

  ngOnDestroy(): void {
    this.stopPolling();
    this.realtimeSubscriptions.unsubscribe();
    this.realtime.disconnect();
  }

  toggleAutoRefresh(): void {
    const next = !this.autoRefresh();
    this.autoRefresh.set(next);
    if (next) {
      this.startPolling();
    } else {
      this.stopPolling();
    }
  }

  togglePasswordVisibility(): void {
    this.showPassword.set(!this.showPassword());
  }

  dismissBanner(): void {
    this.statusBanner.set(null);
  }

  private startPolling(): void {
    this.stopPolling();
    if (!this.autoRefresh()) return;
    this.pollTimer = setInterval(() => {
      if (this.auth.isAuthenticated()) {
        this.refreshAll(true);
      }
    }, 5000);
  }

  private stopPolling(): void {
    if (this.pollTimer !== null) {
      clearInterval(this.pollTimer);
      this.pollTimer = null;
    }
  }

  selectDemoRole(email: string): void {
    this.email = email;
  }

  isSandboxSession(): boolean {
    const currentEmail = this.auth.currentUser()?.email ?? '';
    return (
      currentEmail.endsWith('.local') ||
      currentEmail.startsWith('demo.') ||
      this.sandboxAdapters().some((a) => a.simulated) ||
      Boolean(this.analytics()?.demoBaseline)
    );
  }

  operatorInitials(): string {
    const name = (this.auth.currentUser()?.displayName ?? 'SA').trim();
    if (!name) return 'SA';
    const parts = name.split(/\s+/);
    if (parts.length === 1) return parts[0].slice(0, 2).toUpperCase();
    return `${parts[0][0]}${parts[1][0]}`.toUpperCase();
  }

  onLogin(): void {
    this.loginError.set(null);
    this.loading.set(true);
    this.auth.login(this.email.trim(), this.password).subscribe({
      next: () => {
        this.loading.set(false);
        this.password = '';
        this.showPassword.set(false);
        this.activeTab.set(this.defaultTabForRoles(this.auth.roles()));
        this.refreshAll();
        this.startRealtimeLifecycle();
        this.startPolling();
      },
      error: (err) => {
        this.loading.set(false);
        this.loginError.set(
          err?.error?.message ??
            `Authentication failed. Ensure Spring Boot API is running on ${this.auth.apiBase}.`,
        );
      },
    });
  }

  onLogout(): void {
    this.stopPolling();
    this.realtime.disconnect();
    this.notificationCenter.clearCache();
    this.appState.resetSessionState();
    this.auth.logout();
    this.activeTab.set('overview');
    this.overview.set(null);
    this.emsDashboard.set(null);
    this.liveIncidents.set([]);
    this.selectedIncidentId.set(null);
    this.smartErResults.set([]);
    this.dispatchIncidentId.set(null);
    this.dispatchDetail.set(null);
    this.dispatchRecommendations.set([]);
    this.dispatchError.set(null);
    this.lastDispatchTriggerEl = null;
    this.mapFeed.set(null);
    this.mapFilters.set({ ...DEFAULT_MAP_FILTERS });
    this.responderDirectory.set([]);
    this.hospitals.set([]);
    this.ambulances.set([]);
    this.aeds.set([]);
    this.pharmacies.set([]);
    this.pendingOrders.set([]);
    this.deliveries.set([]);
    this.bloodBanks.set([]);
    this.bloodInventory.set([]);
    this.bloodRequests.set([]);
    this.laboratories.set([]);
    this.labAppointments.set([]);
    this.providers.set([]);
    this.providerAppointments.set([]);
    this.handovers.set([]);
    this.users.set([]);
    this.volunteers.set([]);
    this.auditLogs.set([]);
    this.sandboxAdapters.set([]);
    this.analytics.set(null);
    this.researchReport.set(null);
    this.dirtyCongestionIds.clear();
    this.selectedCongestion = {};
    this.statusBanner.set(null);
    this.loginError.set(null);
    this.incidentFilter.set('');
    this.userFilter.set('');
    this.lastSyncedAt.set('—');
  }

  toggleNotifications(): void {
    this.appState.notificationsOpen.update((open) => !open);
  }

  openNotificationTarget(item: NotificationItem): void {
    const route = (item.actionRoute ?? '').toLowerCase();
    const entityType = (item.entityType ?? '').toUpperCase();
    const entityId = item.entityId ?? '';

    if ((entityType === 'INCIDENT' || route.includes('/emergencies/')) && entityId) {
      this.activeTab.set('overview');
      if (this.auth.hasAnyRole('EMS', 'ADMIN')) {
        this.inspectSmartEr(entityId);
      } else {
        this.selectedIncidentId.set(entityId);
        this.showBanner(
          'Incident selected. Review only the information authorized for your role.',
          'info',
        );
      }
      return;
    }

    if (route.includes('/map')) {
      this.activeTab.set('map');
      return;
    }
    if (route.includes('pharmacy') || entityType.includes('MEDICINE')) {
      this.activeTab.set('pharmacy');
      return;
    }
    if (route.includes('blood') || entityType.includes('BLOOD')) {
      this.activeTab.set('bloodbank');
      return;
    }
    if (route.includes('lab') || route.includes('provider') || entityType.includes('LAB') || entityType.includes('PROVIDER')) {
      this.activeTab.set('providers');
      return;
    }
    if (route.includes('/analytics')) {
      this.activeTab.set('analytics');
      return;
    }
    this.activeTab.set('overview');
  }

  private startRealtimeLifecycle(): void {
    if (!this.realtimeLifecycleStarted) {
      this.realtimeLifecycleStarted = true;
      this.notificationCenter.init();
      this.realtimeSubscriptions.add(
        this.realtime.eccIncidentEvents$.subscribe(() => this.refreshRealtimeOperationalState()),
      );
      this.realtimeSubscriptions.add(
        this.realtime.connected$.subscribe((connected) => {
          if (connected) this.refreshRealtimeOperationalState();
        }),
      );
    }
    // Fetch persisted notifications immediately; NotificationCenter repeats
    // this reconciliation after every STOMP reconnection.
    this.notificationCenter.refreshInbox();
    this.realtime.connect();
  }

  private refreshRealtimeOperationalState(): void {
    if (!this.auth.isAuthenticated()) return;
    if (this.auth.hasAnyRole('EMS', 'ADMIN')) {
      this.api.getEmsDashboard().subscribe({
        next: (dashboard) => {
          this.emsDashboard.set(dashboard);
          this.liveIncidents.set(
            (dashboard['incidents'] as Array<Record<string, unknown>> | undefined) ?? [],
          );
        },
        error: (err) => this.handleConnError(err),
      });
    }
    this.loadMapFeed(true);
  }

  setTab(tab: PortalTab): void {
    this.activeTab.set(tab);
  }

  private handleConnError(err: { status?: number }): void {
    if (err?.status === 0 || err?.status === 504 || err?.status === 502) {
      const msg =
        this.lang() === 'ar'
          ? `الخادم غير متصل: خادم Spring Boot (${this.auth.apiBase}) غير متاح. جميع سجلات قاعدة البيانات محفوظة بأمان في PostgreSQL.`
          : `Backend offline: Spring Boot server (${this.auth.apiBase}) is unreachable. All database records remain safe in PostgreSQL.`;
      this.showBanner(msg, 'error');
    }
  }

  refreshAll(silent = false): void {
    if (!silent) {
      this.statusBanner.set(null);
      this.refreshing.set(true);
      setTimeout(() => this.refreshing.set(false), 600);
    }
    this.lastSyncedAt.set(new Date().toLocaleTimeString());

    const handleConnError = (err: { status?: number }) => this.handleConnError(err);

    if (this.auth.hasAnyRole('ADMIN')) {
      this.api.getAdminOverview().subscribe({ next: (d) => this.overview.set(d), error: handleConnError });
      this.api.getAdminUsers().subscribe({ next: (d) => this.users.set(d), error: handleConnError });
      this.api.getAdminVolunteers().subscribe({ next: (d) => this.volunteers.set(d), error: handleConnError });
      this.api.getAuditLogs().subscribe({ next: (d) => this.auditLogs.set(d), error: handleConnError });
    }

    if (this.auth.hasAnyRole('EMS', 'ADMIN')) {
      this.api.getEmsDashboard().subscribe({
        next: (d) => {
          this.emsDashboard.set(d);
          const list = (d['incidents'] as Array<Record<string, unknown>> | undefined) ?? [];
          this.liveIncidents.set(list);
        },
        error: handleConnError,
      });
      this.api.getSmartErResearchComparison().subscribe({
        next: (d) => this.researchReport.set(d),
        error: () => {},
      });
    }

    if (this.auth.hasAnyRole('EMS', 'ADMIN', 'VOLUNTEER')) {
      this.api.getAnalyticsDashboard().subscribe({
        next: (d) => this.analytics.set(d),
        error: () => {},
      });
    }

    this.api.getSandboxStatus().subscribe({
      next: (adapters) => this.sandboxAdapters.set(adapters),
      error: handleConnError,
    });

    this.loadMapFeed(silent);

    this.api.getHospitals().subscribe({
      next: (list) => {
        this.hospitals.set(list);
        for (const h of list) {
          if (!h.id) continue;
          if (!this.dirtyCongestionIds.has(h.id)) {
            this.selectedCongestion[h.id] = h.estimatedCongestion ?? 35;
          }
        }
      },
      error: handleConnError,
    });

    this.api.getAmbulances().subscribe({ next: (d) => this.ambulances.set(d), error: () => {} });
    this.api.getAeds().subscribe({ next: (d) => this.aeds.set(d), error: () => {} });
    this.api.getPharmacies().subscribe({ next: (d) => this.pharmacies.set(d), error: () => {} });

    if (this.auth.hasAnyRole('PHARMACIST', 'ADMIN')) {
      this.api.getPendingMedicineOrders().subscribe({ next: (d) => this.pendingOrders.set(d), error: () => {} });
      this.api.getDeliveries().subscribe({ next: (d) => this.deliveries.set(d), error: () => {} });
    }

    this.api.getBloodBanks().subscribe({ next: (d) => this.bloodBanks.set(d), error: () => {} });
    this.api.getBloodInventory().subscribe({ next: (d) => this.bloodInventory.set(d), error: () => {} });
    this.api.getBloodRequests().subscribe({ next: (d) => this.bloodRequests.set(d), error: () => {} });
    this.api.getLaboratories().subscribe({ next: (d) => this.laboratories.set(d), error: () => {} });
    this.api.getMedicalProviders().subscribe({ next: (d) => this.providers.set(d), error: () => {} });

    if (this.auth.hasAnyRole('LAB_STAFF', 'DOCTOR', 'ADMIN')) {
      this.api.getAllLabAppointments().subscribe({ next: (d) => this.labAppointments.set(d), error: () => {} });
    }
    if (this.auth.hasAnyRole('DOCTOR', 'ADMIN')) {
      this.api.getAllProviderAppointments().subscribe({ next: (d) => this.providerAppointments.set(d), error: () => {} });
    }
    if (this.auth.hasAnyRole('HOSPITAL', 'EMS', 'DOCTOR', 'ADMIN')) {
      this.api.getPendingHandovers().subscribe({ next: (d) => this.handovers.set(d), error: () => {} });
    }
  }

  loadMapFeed(silent = false): void {
    if (!silent) {
      this.mapLoading.set(true);
    }
    this.api.getMapFeed(this.mapFilters()).subscribe({
      next: (feed) => {
        this.mapFeed.set(feed);
        if (this.mapFilters().includeResponders) {
          this.responderDirectory.set(feed.responders);
        }
        this.mapLoading.set(false);
      },
      error: (err) => {
        this.mapLoading.set(false);
        this.handleConnError(err);
        if (!silent && err?.status === 400) {
          this.showBanner(parseApiErrorMessage(err, 'Invalid spatial map filter.'), 'error');
        }
      },
    });
  }

  onMapFiltersChange(nextFilters: MapFilterState): void {
    this.mapFilters.set({ ...nextFilters });
    this.loadMapFeed();
  }

  onMapInspectSmartEr(incidentId: string): void {
    this.activeTab.set('overview');
    this.inspectSmartEr(incidentId);
  }

  onMapOpenDispatch(incidentId: string): void {
    this.activeTab.set('overview');
    this.openResponderDispatch(incidentId);
  }

  inspectSmartEr(incidentId: string): void {
    this.selectedIncidentId.set(incidentId);
    this.smartErResults.set([]);
    this.api.getSmartErRecommendations(incidentId).subscribe({
      next: (recs) => this.smartErResults.set(recs),
      error: (err) =>
        this.showBanner(
          parseApiErrorMessage(err, 'Could not load Smart ER recommendations for this incident.'),
          'error',
        ),
    });
  }

  openResponderDispatch(incidentId: string): void {
    if (!this.auth.hasAnyRole('EMS', 'ADMIN')) return;
    if (typeof document !== 'undefined' && document.activeElement instanceof HTMLElement) {
      this.lastDispatchTriggerEl = document.activeElement;
    }
    this.dispatchIncidentId.set(incidentId);
    this.dispatchError.set(null);
    this.dispatchLoading.set(true);
    this.dispatchDetail.set(null);
    this.dispatchRecommendations.set([]);

    if (!this.mapFeed() || !this.mapFilters().includeResponders) {
      this.api.getMapFeed({ ...this.mapFilters(), includeResponders: true }).subscribe({
        next: (feed) => {
          this.responderDirectory.set(feed.responders);
          if (!this.mapFeed()) {
            this.mapFeed.set(feed);
          }
        },
        error: (err) => this.handleConnError(err),
      });
    }

    forkJoin({
      detail: this.api.getEmsIncidentDetail(incidentId),
      recommendations: this.api.getSmartDispatchRecommendations(incidentId),
    }).subscribe({
      next: ({ detail, recommendations }) => {
        this.dispatchDetail.set(detail);
        this.dispatchRecommendations.set(recommendations);
        this.dispatchLoading.set(false);
      },
      error: (err) => {
        this.dispatchLoading.set(false);
        const msg = parseApiErrorMessage(err, 'Could not load responder dispatch details.');
        this.dispatchError.set(msg);
        this.showBanner(msg, 'error');
      },
    });
  }

  closeResponderDispatch(): void {
    this.dispatchIncidentId.set(null);
    this.dispatchDetail.set(null);
    this.dispatchRecommendations.set([]);
    this.dispatchError.set(null);
    const trigger = this.lastDispatchTriggerEl;
    this.lastDispatchTriggerEl = null;
    if (trigger && trigger.isConnected) {
      queueMicrotask(() => trigger.focus());
    }
  }

  submitResponderDispatch(event: {
    incidentId: string;
    responders: ResponderAssignmentItem[];
  }): void {
    this.dispatchSubmitting.set(true);
    this.dispatchError.set(null);
    this.api.assignEmsResponders(event.incidentId, event.responders).subscribe({
      next: (updatedDetail) => {
        this.dispatchSubmitting.set(false);
        this.dispatchDetail.set(updatedDetail);
        this.showBanner(
          `Assigned ${event.responders.length} responder(s) to incident ${event.incidentId.slice(0, 8)}…`,
          'success',
        );
        this.refreshAll(true);
      },
      error: (err) => {
        this.dispatchSubmitting.set(false);
        const msg = parseApiErrorMessage(err, 'Failed to assign selected responders.');
        this.dispatchError.set(msg);
        this.showBanner(msg, 'error');
      },
    });
  }

  dispatchEms(incidentId: string): void {
    this.api.assignEmsToIncident(incidentId).subscribe({
      next: () => {
        this.showBanner(`EMS coordination started for incident ${incidentId.slice(0, 8)}...`, 'success');
        this.refreshAll(true);
      },
      error: (err) =>
        this.showBanner(
          parseApiErrorMessage(
            err,
            'Incident already assigned or EMS transition not allowed in current state.',
          ),
          'error',
        ),
    });
  }

  onCongestionInput(hospitalId: string, rawValue: number | string): void {
    const parsed = Number(rawValue);
    this.selectedCongestion[hospitalId] = Number.isNaN(parsed) ? 35 : parsed;
    this.dirtyCongestionIds.add(hospitalId);
  }

  setCongestionPreset(hospitalId: string, pct: number): void {
    this.selectedCongestion[hospitalId] = pct;
    this.dirtyCongestionIds.add(hospitalId);
  }

  resetCongestionDraft(hospitalId: string): void {
    this.dirtyCongestionIds.delete(hospitalId);
    const match = this.hospitals().find((h) => h.id === hospitalId);
    this.selectedCongestion[hospitalId] = match?.estimatedCongestion ?? 35;
  }

  updateCapacity(hospitalId: string): void {
    const raw = Number(this.selectedCongestion[hospitalId] ?? 35);
    const val = Number.isNaN(raw) ? 35 : Math.max(0, Math.min(100, Math.round(raw)));
    this.selectedCongestion[hospitalId] = val;
    this.api.updateHospitalCapacity(hospitalId, val, 'ECC Web Portal Update').subscribe({
      next: () => {
        this.dirtyCongestionIds.delete(hospitalId);
        this.showBanner(`Hospital capacity updated to ${val}% congestion.`, 'success');
        this.refreshAll(true);
      },
      error: (err) =>
        this.showBanner(
          parseApiErrorMessage(err, 'Permission denied or failed to update hospital capacity.'),
          'error',
        ),
    });
  }

  acknowledgeHandover(handoverId: string): void {
    const staff = this.auth.currentUser()?.displayName ?? 'Hospital ER Lead';
    this.api.acknowledgeHandover(handoverId, staff).subscribe({
      next: () => {
        this.showBanner(`Medical handover acknowledged by ${staff}.`, 'success');
        this.refreshAll(true);
      },
      error: () =>
        this.showBanner('Unable to acknowledge handover (requires HOSPITAL/DOCTOR/ADMIN role).', 'error'),
    });
  }

  advanceOrderStatus(orderId: string, status: string): void {
    this.api.updateMedicineOrderStatus(orderId, status).subscribe({
      next: () => {
        this.showBanner(`Pharmacy order updated to ${status}.`, 'success');
        this.refreshAll(true);
      },
      error: () => this.showBanner('Unable to update order status.', 'error'),
    });
  }

  advanceDeliveryStatus(trackingCode: string, status: string): void {
    this.api.updateDeliveryStatus(trackingCode, status).subscribe({
      next: () => {
        this.showBanner(`Delivery ${trackingCode} marked ${status}.`, 'success');
        this.refreshAll(true);
      },
      error: () => this.showBanner('Unable to update delivery status.', 'error'),
    });
  }

  fulfillBloodRequest(requestId: string): void {
    this.api.updateBloodRequestStatus(requestId, 'FULFILLED').subscribe({
      next: () => {
        this.showBanner('Blood request marked FULFILLED.', 'success');
        this.refreshAll(true);
      },
      error: () => this.showBanner('Unable to update blood request status.', 'error'),
    });
  }

  publishLabResult(appId: string): void {
    this.api.publishLabResult(appId, 'Verified Panel Complete — Within Reference Range').subscribe({
      next: () => {
        this.showBanner('Laboratory report published and marked COMPLETED.', 'success');
        this.refreshAll(true);
      },
      error: () => this.showBanner('Unable to publish laboratory result.', 'error'),
    });
  }

  confirmProviderAppointment(appId: string): void {
    this.api.updateProviderAppointmentStatus(appId, 'CONFIRMED').subscribe({
      next: () => {
        this.showBanner('Medical provider appointment CONFIRMED.', 'success');
        this.refreshAll(true);
      },
      error: () => this.showBanner('Unable to update appointment status.', 'error'),
    });
  }

  verifyVolunteerAccount(userId: string): void {
    this.api.verifyVolunteer(userId).subscribe({
      next: () => {
        this.showBanner('Volunteer verified and cleared for Smart Dispatch.', 'success');
        this.refreshAll(true);
      },
      error: () => this.showBanner('Unable to verify volunteer.', 'error'),
    });
  }

  safeRoles(roles: unknown): string[] {
    return Array.isArray(roles) ? roles.map((r) => String(r)) : [];
  }

  formatCoords(loc: unknown): string {
    const obj = loc as Record<string, unknown> | null | undefined;
    if (!obj) return '—';
    const lat = Number(obj['latitude'] ?? 0).toFixed(4);
    const lng = Number(obj['longitude'] ?? 0).toFixed(4);
    return `${lat}, ${lng}`;
  }

  formatTime(ts: unknown): string {
    if (!ts) return '—';
    const raw = String(ts);
    const parsed = new Date(raw);
    if (Number.isNaN(parsed.getTime())) return raw;
    return parsed.toLocaleString(undefined, {
      month: 'short',
      day: '2-digit',
      hour: '2-digit',
      minute: '2-digit',
    });
  }

  priorityClass(priority: unknown): string {
    const p = String(priority ?? '').toUpperCase();
    if (p === 'CRITICAL' || p === 'EMERGENCY') return 'badge-critical';
    if (p === 'HIGH' || p === 'URGENT') return 'badge-high';
    return 'badge-standard';
  }

  statusClass(status: unknown): string {
    const s = String(status ?? '').toUpperCase();
    if (
      s === 'RESOLVED' ||
      s === 'COMPLETED' ||
      s === 'FULFILLED' ||
      s === 'DELIVERED' ||
      s === 'VERIFIED' ||
      s === 'ACTIVE' ||
      s === 'AVAILABLE' ||
      s === 'CONFIRMED'
    ) {
      return 'status-success';
    }
    if (
      s === 'EMS_ASSIGNED' ||
      s === 'RESPONDER_ASSIGNED' ||
      s === 'AMBULANCE_ASSIGNED' ||
      s === 'DISPATCHED' ||
      s === 'IN_TRANSIT' ||
      s === 'EN_ROUTE' ||
      s === 'HOSPITAL_SELECTED'
    ) {
      return 'status-info';
    }
    if (s === 'SEARCHING' || s === 'PENDING' || s === 'SCHEDULED' || s === 'NEW') {
      return 'status-warning';
    }
    if (s === 'CANCELLED' || s === 'DISABLED' || s === 'CRITICAL') {
      return 'status-critical';
    }
    return 'status-muted';
  }

  congestionClass(val: number | null | undefined): string {
    const n = val === null || val === undefined ? 35 : Number(val);
    if (Number.isNaN(n)) return 'bar-green';
    if (n >= 75) return 'bar-red';
    if (n >= 45) return 'bar-amber';
    return 'bar-green';
  }

  bloodLevelPercent(units: unknown): number {
    const n = Number(units ?? 0);
    if (Number.isNaN(n) || n <= 0) return 0;
    return Math.min(100, Math.round((n / 20) * 100));
  }

  bloodLevelClass(units: unknown): string {
    const n = Number(units ?? 0);
    if (n <= 4) return 'blood-critical';
    if (n <= 9) return 'blood-low';
    return 'blood-healthy';
  }

  asPercent(val: unknown): number {
    const n = Number(val ?? 0);
    if (Number.isNaN(n)) return 0;
    return Math.max(0, Math.min(100, n));
  }
}
