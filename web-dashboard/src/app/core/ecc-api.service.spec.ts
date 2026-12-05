import { TestBed } from '@angular/core/testing';
import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { EccApiService } from './ecc-api.service';
import { AuthService } from './auth.service';
import { DEFAULT_MAP_FILTERS } from './ecc.models';

describe('EccApiService', () => {
  let api: EccApiService;
  let auth: AuthService;
  let httpMock: HttpTestingController;

  beforeEach(() => {
    localStorage.clear();
    TestBed.configureTestingModule({
      providers: [provideHttpClient(), provideHttpClientTesting()],
    });
    api = TestBed.inject(EccApiService);
    auth = TestBed.inject(AuthService);
    httpMock = TestBed.inject(HttpTestingController);
  });

  afterEach(() => {
    httpMock.verify();
  });

  it('calls M1 EMS detail, Smart Dispatch recommendations, and multi-responder assign endpoints', () => {
    const incidentId = 'inc-123';

    api.getEmsIncidentDetail(incidentId).subscribe();
    const detailReq = httpMock.expectOne(`${auth.apiBase}/api/ems/incidents/${incidentId}`);
    expect(detailReq.request.method).toBe('GET');
    detailReq.flush({ incident: { id: incidentId }, notes: null, timeline: [], responders: [] });

    api.getSmartDispatchRecommendations(incidentId).subscribe();
    const recReq = httpMock.expectOne(
      `${auth.apiBase}/api/smart-dispatch/incidents/${incidentId}/recommendations`,
    );
    expect(recReq.request.method).toBe('GET');
    recReq.flush([]);

    api
      .assignEmsResponders(incidentId, [
        { volunteerId: 'v-1', taskType: 'PRIMARY_RESPONSE', taskNotes: 'Lead unit' },
      ])
      .subscribe();
    const assignReq = httpMock.expectOne(
      `${auth.apiBase}/api/ems/incidents/${incidentId}/assign-responders`,
    );
    expect(assignReq.request.method).toBe('POST');
    expect(assignReq.request.body).toEqual({
      responders: [{ volunteerId: 'v-1', taskType: 'PRIMARY_RESPONSE', taskNotes: 'Lead unit' }],
    });
    assignReq.flush({ incident: { id: incidentId }, notes: null, timeline: [], responders: [] });
  });

  it('sends explicit layer booleans and non-empty filters to GET /api/map/feed', () => {
    api
      .getMapFeed({
        ...DEFAULT_MAP_FILTERS,
        priority: 'CRITICAL',
        status: 'SEARCHING',
        emergencyType: 'CARDIAC',
        includeAeds: false,
      })
      .subscribe();

    const req = httpMock.expectOne((r) => r.url === `${auth.apiBase}/api/map/feed`);
    expect(req.request.method).toBe('GET');
    expect(req.request.params.get('includeIncidents')).toBe('true');
    expect(req.request.params.get('includeResponders')).toBe('true');
    expect(req.request.params.get('includeHospitals')).toBe('true');
    expect(req.request.params.get('includeAeds')).toBe('false');
    expect(req.request.params.get('includeAmbulances')).toBe('true');
    expect(req.request.params.get('priority')).toBe('CRITICAL');
    expect(req.request.params.get('status')).toBe('SEARCHING');
    expect(req.request.params.get('emergencyType')).toBe('CARDIAC');
    req.flush({
      prototypeDisclaimer: 'Prototype',
      generatedAt: '2026-11-25T20:00:00Z',
      roleScope: 'EMS_ADMIN',
      incidents: [],
      responders: [],
      hospitals: [],
      aeds: [],
      ambulances: [],
    });
  });

  it('omits empty map filters and fetches sandbox adapter status', () => {
    api.getMapFeed({ ...DEFAULT_MAP_FILTERS }).subscribe();
    const mapReq = httpMock.expectOne((r) => r.url === `${auth.apiBase}/api/map/feed`);
    expect(mapReq.request.params.has('priority')).toBe(false);
    expect(mapReq.request.params.has('status')).toBe(false);
    expect(mapReq.request.params.has('emergencyType')).toBe(false);
    mapReq.flush({
      prototypeDisclaimer: 'Prototype',
      generatedAt: '2026-11-25T20:00:00Z',
      roleScope: 'USER',
      incidents: [],
      responders: [],
      hospitals: [],
      aeds: [],
      ambulances: [],
    });

    api.getSandboxStatus().subscribe();
    const sandboxReq = httpMock.expectOne(`${auth.apiBase}/api/analytics/sandbox-status`);
    expect(sandboxReq.request.method).toBe('GET');
    sandboxReq.flush([]);
  });
});
