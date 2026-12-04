import { TestBed } from '@angular/core/testing';
import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { App } from './app';
import { AuthService } from './core/auth.service';
import { R5_PROTOTYPE_DISCLAIMER, R5_PROTOTYPE_DISCLAIMER_AR } from './core/ecc.models';

function flushPendingNotificationSync(httpMock: HttpTestingController, apiBase: string): void {
  for (const request of httpMock.match(`${apiBase}/api/notifications?unreadOnly=false`)) {
    request.flush([]);
  }
  for (const request of httpMock.match(`${apiBase}/api/notifications/unread-count`)) {
    request.flush({ unreadCount: 0 });
  }
}

describe('App', () => {
  beforeEach(async () => {
    localStorage.clear();
    await TestBed.configureTestingModule({
      imports: [App],
      providers: [provideHttpClient(), provideHttpClientTesting()],
    }).compileComponents();
  });

  afterEach(() => {
    localStorage.clear();
  });

  it('should create the Smart Aid ECC portal app', () => {
    const fixture = TestBed.createComponent(App);
    const app = fixture.componentInstance;
    expect(app).toBeTruthy();
    fixture.destroy();
  });

  it('should render ECC login header, R5 safety framing, and all 9 demo role chips when unauthenticated', () => {
    localStorage.clear();
    const fixture = TestBed.createComponent(App);
    fixture.detectChanges();
    const compiled = fixture.nativeElement as HTMLElement;
    expect(compiled.querySelector('h1')?.textContent).toContain('The Right Help.');
    expect(compiled.querySelector('h2')?.textContent).toContain('Emergency Command Center');
    const chips = compiled.querySelectorAll('.role-chip');
    expect(chips.length).toBe(9);
    expect(compiled.textContent).toContain('NOT a certified medical device');
    expect(compiled.textContent).toContain(R5_PROTOTYPE_DISCLAIMER);
    fixture.destroy();
  });

  it('should classify semantic status badges, congestion levels, and filter incidents', () => {
    const fixture = TestBed.createComponent(App);
    const app = fixture.componentInstance;

    expect(app.statusClass('COMPLETED')).toBe('status-success');
    expect(app.statusClass('EMS_ASSIGNED')).toBe('status-info');
    expect(app.statusClass('SEARCHING')).toBe('status-warning');
    expect(app.statusClass('CANCELLED')).toBe('status-critical');
    expect(app.congestionClass(25)).toBe('bar-green');
    expect(app.congestionClass(60)).toBe('bar-amber');
    expect(app.congestionClass(85)).toBe('bar-red');
    expect(app.asPercent(140)).toBe(100);
    expect(app.asPercent(-5)).toBe(0);

    app.liveIncidents.set([
      { id: '1111aaaa', emergencyType: 'CARDIAC', priority: 'CRITICAL', status: 'SEARCHING' },
      { id: '2222bbbb', emergencyType: 'MEDICAL', priority: 'STANDARD', status: 'EMS_ASSIGNED' },
    ]);
    app.incidentFilter.set('cardiac');
    expect(app.filteredIncidents().length).toBe(1);
    expect(app.filteredIncidents()[0]['id']).toBe('1111aaaa');
    fixture.destroy();
  });

  it('should route each operational role to its default portal tab and classify error banners cleanly', () => {
    const fixture = TestBed.createComponent(App);
    const app = fixture.componentInstance;

    expect(app.defaultTabForRoles(['ADMIN'])).toBe('overview');
    expect(app.defaultTabForRoles(['EMS'])).toBe('overview');
    expect(app.defaultTabForRoles(['HOSPITAL'])).toBe('hospitals');
    expect(app.defaultTabForRoles(['PHARMACIST'])).toBe('pharmacy');
    expect(app.defaultTabForRoles(['BLOOD_BANK_STAFF'])).toBe('bloodbank');
    expect(app.defaultTabForRoles(['LAB_STAFF'])).toBe('providers');
    expect(app.defaultTabForRoles(['DOCTOR'])).toBe('providers');
    expect(app.defaultTabForRoles(['VOLUNTEER'])).toBe('overview');
    expect(app.defaultTabForRoles(['USER'])).toBe('overview');

    app.showBanner('Permission denied', 'error');
    expect(app.bannerTone()).toBe('error');
    expect(app.statusBanner()).toBe('Permission denied');

    expect(app.safeRoles(undefined)).toEqual([]);
    expect(app.safeRoles(['ADMIN', 'EMS'])).toEqual(['ADMIN', 'EMS']);
    expect(app.congestionClass(null)).toBe('bar-green');
    fixture.destroy();
  });

  it('routes notification actions to the existing authorized command-center tab', () => {
    const fixture = TestBed.createComponent(App);
    const app = fixture.componentInstance;

    app.openNotificationTarget({
      id: 'blood-1', type: 'BLOOD_REQUEST_CREATED', title: 'Blood request', body: 'Review request.',
      read: false, createdAt: '2026-12-04T14:00:00Z', entityType: 'BLOOD_REQUEST',
      entityId: 'blood-1', actionRoute: '/healthcare/blood/requests/blood-1',
    });
    expect(app.activeTab()).toBe('bloodbank');

    app.openNotificationTarget({
      id: 'map-1', type: 'STATUS_CHANGED', title: 'Map update', body: 'Review map.',
      read: false, createdAt: '2026-12-04T14:00:00Z', actionRoute: '/map',
    });
    expect(app.activeTab()).toBe('map');
    fixture.destroy();
  });

  it('should sync hospital congestion without clobbering dirty edits and preserve offline resilience banner', () => {
    const auth = TestBed.inject(AuthService);
    const httpMock = TestBed.inject(HttpTestingController);
    auth.session.set({
      accessToken: 'token',
      refreshToken: 'refresh',
      tokenType: 'Bearer',
      expiresInSeconds: 3600,
      user: {
        id: 'hosp-user',
        email: 'hospital@example.org',
        displayName: 'Hospital Coordinator',
        roles: ['HOSPITAL'],
      },
    });

    const fixture = TestBed.createComponent(App);
    const app = fixture.componentInstance;
    app.autoRefresh.set(false);
    fixture.detectChanges();

    const apiBase = auth.apiBase;

    // Non-EMS/ADMIN role should NOT hit admin/ems/analytics endpoints
    expect(httpMock.match(`${apiBase}/api/ems/dashboard`).length).toBe(0);
    expect(httpMock.match(`${apiBase}/api/analytics/dashboard`).length).toBe(0);
    expect(httpMock.match(`${apiBase}/api/analytics/research/smart-er-comparison`).length).toBe(0);

    // Flush hospitals with real estimatedCongestion = 65
    httpMock.expectOne(`${apiBase}/api/hospitals`).flush([
      {
        id: 'h-1',
        name: 'DEMO • Cairo Cardiac Unit',
        latitude: 30.0362,
        longitude: 31.2201,
        estimatedCongestion: 65,
        verified: true,
        specialties: ['CARDIOLOGY'],
        resources: ['ICU'],
        sandboxData: true,
        updatedAt: '2026-11-25T20:00:00Z',
      },
    ]);

    // Flush remaining authenticated requests (simulate offline error on sandbox-status to test resilience banner)
    httpMock
      .expectOne(`${apiBase}/api/analytics/sandbox-status`)
      .error(new ProgressEvent('error'), { status: 0, statusText: 'Unknown Error' });

    expect(app.bannerTone()).toBe('error');
    expect(app.statusBanner()).toContain(`Backend offline: Spring Boot server (${apiBase}) is unreachable.`);

    // Flush remaining open requests cleanly
    for (const path of [
      '/api/ambulances',
      '/api/aed-devices',
      '/api/pharmacies',
      '/api/blood-banks',
      '/api/blood-banks/inventory',
      '/api/blood-requests',
      '/api/laboratories',
      '/api/medical-providers',
      '/api/handovers/pending',
    ]) {
      httpMock.expectOne(`${apiBase}${path}`).flush([]);
    }
    httpMock
      .expectOne((r) => r.url === `${apiBase}/api/map/feed`)
      .flush({
        prototypeDisclaimer: R5_PROTOTYPE_DISCLAIMER,
        generatedAt: '2026-11-25T20:00:00Z',
        roleScope: 'HOSPITAL',
        incidents: [],
        responders: [],
        hospitals: [],
        aeds: [],
        ambulances: [],
      });

    expect(app.selectedCongestion['h-1']).toBe(65);
    fixture.detectChanges();

    const compiled = fixture.nativeElement as HTMLElement;
    expect(compiled.textContent).toContain('DEMO • LOCAL_SANDBOX');
    expect(compiled.textContent).toContain('CARDIOLOGY');
    expect(compiled.textContent).toContain('ICU');
    expect(compiled.textContent).toContain(R5_PROTOTYPE_DISCLAIMER);

    // Operator edits congestion to 80 -> dirty tracking preserves 80 across polling
    app.setCongestionPreset('h-1', 80);
    expect(app.dirtyCongestionIds.has('h-1')).toBe(true);

    app.refreshAll(true);
    httpMock.expectOne(`${apiBase}/api/hospitals`).flush([
      {
        id: 'h-1',
        name: 'DEMO • Cairo Cardiac Unit',
        latitude: 30.0362,
        longitude: 31.2201,
        estimatedCongestion: 42,
        verified: true,
        specialties: ['CARDIOLOGY'],
        resources: ['ICU'],
        sandboxData: true,
        updatedAt: '2026-11-25T20:01:00Z',
      },
    ]);
    for (const path of [
      '/api/analytics/sandbox-status',
      '/api/ambulances',
      '/api/aed-devices',
      '/api/pharmacies',
      '/api/blood-banks',
      '/api/blood-banks/inventory',
      '/api/blood-requests',
      '/api/laboratories',
      '/api/medical-providers',
      '/api/handovers/pending',
    ]) {
      httpMock.expectOne(`${apiBase}${path}`).flush([]);
    }
    httpMock
      .expectOne((r) => r.url === `${apiBase}/api/map/feed`)
      .flush({
        prototypeDisclaimer: R5_PROTOTYPE_DISCLAIMER,
        generatedAt: '2026-11-25T20:01:00Z',
        roleScope: 'HOSPITAL',
        incidents: [],
        responders: [],
        hospitals: [],
        aeds: [],
        ambulances: [],
      });

    expect(app.selectedCongestion['h-1']).toBe(80);
    app.resetCongestionDraft('h-1');
    expect(app.selectedCongestion['h-1']).toBe(42);

    flushPendingNotificationSync(httpMock, apiBase);
    httpMock.verify();
    fixture.destroy();
  });

  it('should gate VOLUNTEER analytics strictly and support EMS multi-responder dispatch & Spatial Map tab', () => {
    const auth = TestBed.inject(AuthService);
    const httpMock = TestBed.inject(HttpTestingController);

    // 1) Test VOLUNTEER RBAC gating (calls dashboard, never research/smart-er-comparison)
    auth.session.set({
      accessToken: 'token-v',
      refreshToken: 'refresh-v',
      tokenType: 'Bearer',
      expiresInSeconds: 3600,
      user: {
        id: 'vol-user',
        email: 'demo.volunteer@smartaid.local',
        displayName: 'Demo Responder',
        roles: ['USER', 'VOLUNTEER'],
      },
    });

    const volFixture = TestBed.createComponent(App);
    const volApp = volFixture.componentInstance;
    volApp.autoRefresh.set(false);
    volFixture.detectChanges();

    const apiBase = auth.apiBase;
    expect(httpMock.match(`${apiBase}/api/analytics/research/smart-er-comparison`).length).toBe(0);
    httpMock.expectOne(`${apiBase}/api/analytics/dashboard`).flush({
      totalIncidents: 2,
      activeIncidents: 2,
      resolvedIncidents: 0,
      averageResponseTimeMinutes: 6.5,
      volunteerAcceptanceRatePercent: 88,
      incidentsByType: {},
      incidentsByPriority: {},
      totalHospitals: 3,
      totalAeds: 3,
      availableAmbulances: 3,
      demoBaseline: true,
      dataSource: 'LOCAL_SANDBOX',
      disclaimer: 'Sandbox analytics disclaimer',
      adapters: [],
    });
    httpMock.expectOne(`${apiBase}/api/analytics/sandbox-status`).flush([
      {
        adapterKey: 'traffic_routing_eta',
        adapterName: 'Traffic ETA Heuristic',
        mode: 'LOCAL_SANDBOX',
        simulated: true,
        badge: 'DEMO • LOCAL_SANDBOX',
        disclaimer: 'Straight-line 39 km/h estimate',
      },
    ]);
    for (const path of [
      '/api/hospitals',
      '/api/ambulances',
      '/api/aed-devices',
      '/api/pharmacies',
      '/api/blood-banks',
      '/api/blood-banks/inventory',
      '/api/blood-requests',
      '/api/laboratories',
      '/api/medical-providers',
    ]) {
      httpMock.expectOne(`${apiBase}${path}`).flush([]);
    }
    httpMock
      .expectOne((r) => r.url === `${apiBase}/api/map/feed`)
      .flush({
        prototypeDisclaimer: R5_PROTOTYPE_DISCLAIMER,
        generatedAt: '2026-11-25T20:00:00Z',
        roleScope: 'VOLUNTEER',
        incidents: [],
        responders: [],
        hospitals: [],
        aeds: [],
        ambulances: [],
      });

    volApp.setTab('analytics');
    volFixture.detectChanges();
    expect((volFixture.nativeElement as HTMLElement).textContent).toContain('Traffic ETA Heuristic');
    expect((volFixture.nativeElement as HTMLElement).textContent).toContain('Role-scoped view');
    volFixture.destroy();

    // 2) Test EMS multi-responder dispatch + 409 error parsing + Spatial Map tab
    auth.session.set({
      accessToken: 'token-ems',
      refreshToken: 'refresh-ems',
      tokenType: 'Bearer',
      expiresInSeconds: 3600,
      user: {
        id: 'ems-user',
        email: 'demo.ems@smartaid.local',
        displayName: 'EMS Coordinator',
        roles: ['USER', 'EMS'],
      },
    });

    const emsFixture = TestBed.createComponent(App);
    const emsApp = emsFixture.componentInstance;
    emsApp.autoRefresh.set(false);
    emsFixture.detectChanges();

    httpMock.expectOne(`${apiBase}/api/ems/dashboard`).flush({
      activeIncidents: 1,
      criticalIncidents: 1,
      incidents: [
        {
          id: 'inc-999',
          emergencyType: 'CARDIAC',
          status: 'SEARCHING',
          priority: 'CRITICAL',
          location: { latitude: 30.0478, longitude: 31.2388 },
          createdAt: '2026-11-25T20:00:00Z',
        },
      ],
    });
    httpMock.expectOne(`${apiBase}/api/analytics/research/smart-er-comparison`).flush({
      benchmarks: [],
      nearestAverageScore: 70,
      randomAverageScore: 45,
      smartErAverageScore: 91,
      summaryNotes: 'Smart ER outperforms baselines',
      demoBaseline: true,
      dataSource: 'LOCAL_SANDBOX',
      disclaimer: 'Simulated research comparison disclaimer',
    });
    httpMock.expectOne(`${apiBase}/api/analytics/dashboard`).flush({
      totalIncidents: 1,
      activeIncidents: 1,
      resolvedIncidents: 0,
      averageResponseTimeMinutes: 5,
      volunteerAcceptanceRatePercent: 92,
      incidentsByType: {},
      incidentsByPriority: {},
      totalHospitals: 3,
      totalAeds: 3,
      availableAmbulances: 3,
      demoBaseline: true,
      dataSource: 'LOCAL_SANDBOX',
      disclaimer: 'Analytics disclaimer',
      adapters: [],
    });
    httpMock.expectOne(`${apiBase}/api/analytics/sandbox-status`).flush([]);
    for (const path of [
      '/api/hospitals',
      '/api/ambulances',
      '/api/aed-devices',
      '/api/pharmacies',
      '/api/blood-banks',
      '/api/blood-banks/inventory',
      '/api/blood-requests',
      '/api/laboratories',
      '/api/medical-providers',
      '/api/handovers/pending',
    ]) {
      httpMock.expectOne(`${apiBase}${path}`).flush([]);
    }
    httpMock
      .expectOne((r) => r.url === `${apiBase}/api/map/feed`)
      .flush({
        prototypeDisclaimer: R5_PROTOTYPE_DISCLAIMER,
        generatedAt: '2026-11-25T20:00:00Z',
        roleScope: 'EMS_ADMIN',
        incidents: [],
        responders: [],
        hospitals: [],
        aeds: [],
        ambulances: [],
      });

    // Open multi-responder dispatch panel & verify 409 error surfacing
    emsApp.openResponderDispatch('inc-999');
    httpMock.expectOne(`${apiBase}/api/ems/incidents/inc-999`).flush({
      incident: {
        id: 'inc-999',
        emergencyType: 'CARDIAC',
        status: 'SEARCHING',
        priority: 'CRITICAL',
        location: { latitude: 30.0478, longitude: 31.2388 },
        createdAt: '2026-11-25T20:00:00Z',
      },
      notes: null,
      timeline: [],
      responders: [],
    });
    httpMock.expectOne(`${apiBase}/api/smart-dispatch/incidents/inc-999/recommendations`).flush([
      {
        responderId: 'vol-a',
        score: 94,
        etaMinutes: 3,
        matchingSkills: ['CPR', 'AED'],
        reasons: ['0.5 km estimated distance'],
      },
    ]);

    emsApp.submitResponderDispatch({
      incidentId: 'inc-999',
      responders: [{ volunteerId: 'vol-a', taskType: 'PRIMARY_RESPONSE' }],
    });
    httpMock.expectOne(`${apiBase}/api/ems/incidents/inc-999/assign-responders`).flush(
      {
        code: 'MAX_RESPONDERS_ASSIGNED',
        message: 'Maximum 3 active responders can be assigned to an incident',
      },
      { status: 409, statusText: 'Conflict' },
    );

    expect(emsApp.dispatchError()).toContain('MAX_RESPONDERS_ASSIGNED');
    expect(emsApp.statusBanner()).toContain('MAX_RESPONDERS_ASSIGNED');

    // Switch to map tab and verify SpatialMapComponent renders
    emsApp.setTab('map');
    emsFixture.detectChanges();
    expect((emsFixture.nativeElement as HTMLElement).querySelector('app-spatial-map')).toBeTruthy();

    flushPendingNotificationSync(httpMock, apiBase);
    httpMock.verify();
    emsFixture.destroy();
  });

  it('should toggle EN/AR RTL/LTR, refresh responder directory when map layer is off, close dispatch on Escape, and clear all session signals on logout', () => {
    const auth = TestBed.inject(AuthService);
    const httpMock = TestBed.inject(HttpTestingController);

    // 1) Unauthenticated language toggle EN <-> AR
    const loginFixture = TestBed.createComponent(App);
    const loginApp = loginFixture.componentInstance;
    loginFixture.detectChanges();
    expect(document.documentElement.lang).toBe('en');
    expect(document.documentElement.dir).toBe('ltr');

    loginApp.setLang('ar');
    loginFixture.detectChanges();
    expect(document.documentElement.lang).toBe('ar');
    expect(document.documentElement.dir).toBe('rtl');
    expect((loginFixture.nativeElement as HTMLElement).textContent).toContain(R5_PROTOTYPE_DISCLAIMER_AR);
    expect((loginFixture.nativeElement as HTMLElement).textContent).toContain('مركز قيادة الطوارئ');

    loginApp.setLang('en');
    loginFixture.detectChanges();
    expect(document.documentElement.lang).toBe('en');
    expect(document.documentElement.dir).toBe('ltr');
    loginFixture.destroy();

    // 2) Authenticated EMS/ADMIN responder directory refresh + Escape + full logout cleanup
    auth.session.set({
      accessToken: 'token-admin',
      refreshToken: 'refresh-admin',
      tokenType: 'Bearer',
      expiresInSeconds: 3600,
      user: {
        id: 'admin-user',
        email: 'demo.admin@smartaid.local',
        displayName: 'Admin Operator',
        roles: ['USER', 'ADMIN', 'EMS'],
      },
    });

    const fixture = TestBed.createComponent(App);
    const app = fixture.componentInstance;
    app.autoRefresh.set(false);
    // Toggle Responders layer OFF before opening dispatch
    app.mapFilters.set({ ...app.mapFilters(), includeResponders: false });
    fixture.detectChanges();

    const apiBase = auth.apiBase;
    httpMock.expectOne(`${apiBase}/api/admin/overview`).flush({ ok: true });
    httpMock.expectOne(`${apiBase}/api/admin/users`).flush([{ id: 'u1', displayName: 'U1', email: 'u1@local', roles: ['USER'], enabled: true }]);
    httpMock.expectOne(`${apiBase}/api/admin/volunteers`).flush([{ userId: 'v1', displayName: 'Vol 1', email: 'v1@local', verified: true, available: true }]);
    httpMock.expectOne(`${apiBase}/api/admin/audit-logs`).flush([{ id: 'log1', action: 'LOGIN', entityType: 'USER', createdAt: '2026-11-26T10:00:00Z' }]);
    httpMock.expectOne(`${apiBase}/api/ems/dashboard`).flush({
      activeIncidents: 1,
      criticalIncidents: 0,
      incidents: [{ id: 'inc-500', emergencyType: 'MEDICAL', status: 'SEARCHING', priority: 'HIGH', location: { latitude: 30.04, longitude: 31.23 }, createdAt: '2026-11-26T10:00:00Z' }],
    });
    httpMock.expectOne(`${apiBase}/api/analytics/research/smart-er-comparison`).flush({
      benchmarks: [], nearestAverageScore: 70, randomAverageScore: 50, smartErAverageScore: 90,
      summaryNotes: 'ok', demoBaseline: true, dataSource: 'LOCAL_SANDBOX', disclaimer: 'd',
    });
    httpMock.expectOne(`${apiBase}/api/analytics/dashboard`).flush({
      totalIncidents: 1, activeIncidents: 1, resolvedIncidents: 0, averageResponseTimeMinutes: 5,
      volunteerAcceptanceRatePercent: 90, incidentsByType: {}, incidentsByPriority: {},
      totalHospitals: 1, totalAeds: 1, availableAmbulances: 1, demoBaseline: true,
      dataSource: 'LOCAL_SANDBOX', disclaimer: 'd', adapters: [],
    });
    httpMock.expectOne(`${apiBase}/api/analytics/sandbox-status`).flush([]);
    httpMock.expectOne(`${apiBase}/api/hospitals`).flush([
      {
        id: 'h-1', name: 'Demo Hosp', latitude: 30.04, longitude: 31.23,
        estimatedCongestion: 30, verified: true, specialties: [], resources: [], sandboxData: true, updatedAt: '2026-11-26T10:00:00Z',
      },
    ]);
    for (const path of [
      '/api/ambulances',
      '/api/aed-devices',
      '/api/pharmacies',
      '/api/pharmacies/orders/pending',
      '/api/medical-deliveries',
      '/api/blood-banks',
      '/api/blood-banks/inventory',
      '/api/blood-requests',
      '/api/laboratories',
      '/api/medical-providers',
      '/api/lab-appointments',
      '/api/provider-appointments',
      '/api/handovers/pending',
    ]) {
      httpMock.expectOne(`${apiBase}${path}`).flush([]);
    }
    httpMock.expectOne((r) => r.url === `${apiBase}/api/map/feed`).flush({
      prototypeDisclaimer: R5_PROTOTYPE_DISCLAIMER,
      generatedAt: '2026-11-26T10:00:00Z',
      roleScope: 'EMS_ADMIN',
      incidents: [],
      responders: [],
      hospitals: [],
      aeds: [],
      ambulances: [],
    });

    // Opening dispatch when includeResponders=false must fetch /api/map/feed with includeResponders=true
    app.openResponderDispatch('inc-500');
    const dirReq = httpMock.expectOne(
      (r) => r.url === `${apiBase}/api/map/feed` && r.params.get('includeResponders') === 'true',
    );
    dirReq.flush({
      prototypeDisclaimer: R5_PROTOTYPE_DISCLAIMER,
      generatedAt: '2026-11-26T10:01:00Z',
      roleScope: 'EMS_ADMIN',
      incidents: [],
      responders: [
        {
          volunteerId: 'v-busy',
          displayName: 'Tariq Busy',
          latitude: 30.045,
          longitude: 31.236,
          available: true,
          activeMissionId: 'inc-other',
          taskType: 'PRIMARY_RESPONSE',
          distanceKm: 0.4,
          skills: ['CPR'],
        },
      ],
      hospitals: [],
      aeds: [],
      ambulances: [],
    });
    httpMock.expectOne(`${apiBase}/api/ems/incidents/inc-500`).flush({
      incident: { id: 'inc-500', emergencyType: 'MEDICAL', status: 'SEARCHING', priority: 'HIGH', location: { latitude: 30.04, longitude: 31.23 }, createdAt: '2026-11-26T10:00:00Z' },
      notes: null, timeline: [], responders: [],
    });
    httpMock.expectOne(`${apiBase}/api/smart-dispatch/incidents/inc-500/recommendations`).flush([]);

    expect(app.responderDirectory().length).toBe(1);
    expect(app.dispatchIncidentId()).toBe('inc-500');

    // Escape closes dispatch panel
    document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
    expect(app.dispatchIncidentId()).toBeNull();

    // Logout clears all pre-existing and M3 session signals
    app.onLogout();
    httpMock.expectOne(`${apiBase}/api/auth/logout`).flush({});
    expect(app.users()).toEqual([]);
    expect(app.volunteers()).toEqual([]);
    expect(app.auditLogs()).toEqual([]);
    expect(app.liveIncidents()).toEqual([]);
    expect(app.hospitals()).toEqual([]);
    expect(app.handovers()).toEqual([]);
    expect(app.pendingOrders()).toEqual([]);
    expect(app.deliveries()).toEqual([]);
    expect(app.bloodRequests()).toEqual([]);
    expect(app.labAppointments()).toEqual([]);
    expect(app.providerAppointments()).toEqual([]);
    expect(app.emsDashboard()).toBeNull();
    expect(app.analytics()).toBeNull();
    expect(app.researchReport()).toBeNull();
    expect(app.responderDirectory()).toEqual([]);

    flushPendingNotificationSync(httpMock, apiBase);
    httpMock.verify();
    fixture.destroy();
  });
});
