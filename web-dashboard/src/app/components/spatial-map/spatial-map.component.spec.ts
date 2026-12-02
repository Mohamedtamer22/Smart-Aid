import { TestBed } from '@angular/core/testing';
import {
  CAIRO_DEFAULT_BOUNDS,
  MAP_HEIGHT,
  MAP_WIDTH,
  SpatialMapComponent,
  applyDeterministicOverlapOffsets,
  computeBoundsWithPadding,
  createProjection,
  projectCoordinate,
} from './spatial-map.component';
import {
  DEFAULT_MAP_FILTERS,
  MapFeedResponse,
  R5_PROTOTYPE_DISCLAIMER_AR,
} from '../../core/ecc.models';

describe('SpatialMapComponent & projection helpers', () => {
  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [SpatialMapComponent],
    }).compileComponents();
  });

  it('falls back to Cairo bounds when empty and applies zero-span padding for single coordinates', () => {
    expect(computeBoundsWithPadding([])).toEqual(CAIRO_DEFAULT_BOUNDS);

    const singleBounds = computeBoundsWithPadding([{ latitude: 30.0444, longitude: 31.2357 }]);
    expect(singleBounds.maxLat - singleBounds.minLat).toBeGreaterThan(0.03);
    expect(singleBounds.maxLon - singleBounds.minLon).toBeGreaterThan(0.03);

    const proj = createProjection(singleBounds);
    const center = projectCoordinate(30.0444, 31.2357, proj);
    expect(Math.round(center.x)).toBe(450);
    expect(Math.round(center.y)).toBe(280);
  });

  it('separates co-located markers deterministically so none are hidden', () => {
    const separated = applyDeterministicOverlapOffsets([
      {
        key: 'aed:tahrir-aed-2',
        baseX: 450,
        baseY: 280,
        x: 450,
        y: 280,
        clustered: false,
      },
      {
        key: 'responder:demo-resp',
        baseX: 450,
        baseY: 280,
        x: 450,
        y: 280,
        clustered: false,
      },
    ]);

    expect(separated[0].clustered).toBe(true);
    expect(separated[1].clustered).toBe(true);
    const dist = Math.hypot(separated[0].x - separated[1].x, separated[0].y - separated[1].y);
    expect(dist).toBeGreaterThan(20);
  });

  it('plots all 5 entity layers, guards null coordinates, opens detail drawer, and emits filter/action events', () => {
    const fixture = TestBed.createComponent(SpatialMapComponent);
    const comp = fixture.componentInstance;

    const sampleFeed: MapFeedResponse = {
      prototypeDisclaimer: 'Prototype map disclaimer R5',
      generatedAt: '2026-11-25T20:00:00Z',
      roleScope: 'EMS_ADMIN',
      incidents: [
        {
          id: 'inc-cardiac-1',
          emergencyType: 'CARDIAC',
          priority: 'CRITICAL',
          status: 'SEARCHING',
          latitude: 30.0478,
          longitude: 31.2388,
          createdAt: '2026-11-25T19:50:00Z',
          assignedResponderCount: 1,
          triagePriority: 'RED',
          notesSummary: 'Chest pain near downtown',
        },
      ],
      responders: [
        {
          volunteerId: 'resp-1',
          displayName: 'Demo Responder',
          latitude: 30.0444,
          longitude: 31.2357,
          available: true,
          activeMissionId: null,
          taskType: null,
          distanceKm: null,
          skills: ['CPR', 'AED'],
        },
      ],
      hospitals: [
        {
          id: 'hosp-1',
          name: 'DEMO • Nile Cardiac Center',
          latitude: 30.0502,
          longitude: 31.2401,
          estimatedCongestion: 24,
          verified: true,
          specialties: ['CARDIOLOGY'],
          resources: ['CATH_LAB'],
          sandboxData: true,
          updatedAt: '2026-11-25T19:55:00Z',
        },
      ],
      aeds: [
        {
          id: 'aed-1',
          label: 'Tahrir Metro Station AED #2',
          resourceType: 'AED',
          latitude: 30.0444,
          longitude: 31.2357,
          availabilityStatus: 'AVAILABLE',
          verified: true,
          updatedAt: '2026-11-25T19:55:00Z',
          distanceMeters: null,
        },
      ],
      ambulances: [
        {
          id: 'amb-1',
          callSign: 'MEDIC-01',
          status: 'AVAILABLE',
          latitude: 30.048,
          longitude: 31.239,
          updatedAt: '2026-11-25T19:55:00Z',
        },
        {
          id: 'amb-no-gps',
          callSign: 'MEDIC-OFFLINE',
          status: 'MAINTENANCE',
          latitude: null,
          longitude: null,
          updatedAt: '2026-11-25T19:55:00Z',
        },
      ],
    };

    comp.feed = sampleFeed;
    comp.filters = { ...DEFAULT_MAP_FILTERS };
    comp.canDispatch = true;
    comp.ngOnChanges({
      feed: { currentValue: sampleFeed, previousValue: null, firstChange: true, isFirstChange: () => true },
      filters: {
        currentValue: comp.filters,
        previousValue: null,
        firstChange: true,
        isFirstChange: () => true,
      },
    });
    fixture.detectChanges();

    expect(comp.plottedMarkers.length).toBe(5);
    expect(comp.skippedNullCoordCount).toBe(1);

    const el = fixture.nativeElement as HTMLElement;
    expect(el.textContent).toContain('EMS_ADMIN');
    expect(el.textContent).toContain('Prototype map disclaimer R5');
    expect(el.querySelectorAll('.map-marker-btn').length).toBe(5);

    // Click incident marker to open detail drawer
    const incidentMarker = comp.plottedMarkers.find((m) => m.kind === 'incident')!;
    comp.selectMarker(incidentMarker);
    fixture.detectChanges();

    const drawer = el.querySelector('.map-drawer');
    expect(drawer?.textContent).toContain('Chest pain near downtown');

    let inspectedId = '';
    let dispatchedId = '';
    comp.inspectSmartEr.subscribe((id) => (inspectedId = id));
    comp.openDispatch.subscribe((id) => (dispatchedId = id));

    const buttons = Array.from(drawer!.querySelectorAll('button'));
    buttons.find((b) => b.textContent?.includes('Inspect Smart ER'))?.click();
    buttons.find((b) => b.textContent?.includes('Dispatch Responders'))?.click();
    expect(inspectedId).toBe('inc-cardiac-1');
    expect(dispatchedId).toBe('inc-cardiac-1');

    // Toggle layer emits updated filter state
    let latestFilters = comp.filters;
    comp.filtersChange.subscribe((f) => (latestFilters = f));
    comp.toggleLayer('includeAeds');
    expect(latestFilters.includeAeds).toBe(false);

    // Zoom controls work
    comp.zoomIn();
    expect(comp.zoom).toBeGreaterThan(1);
    comp.resetCairoCenter();
    expect(comp.zoom).toBe(1);
    expect(comp.forceCairoDefaultBounds).toBe(true);
  });

  it('clamps pan bounds, exposes accessible SVG group structure, closes drawer on Escape, and supports Arabic R5 text', () => {
    const fixture = TestBed.createComponent(SpatialMapComponent);
    const comp = fixture.componentInstance;
    comp.feed = {
      prototypeDisclaimer: 'Prototype map disclaimer R5',
      generatedAt: '2026-11-26T16:00:00Z',
      roleScope: 'EMS_ADMIN',
      incidents: [
        {
          id: 'inc-a11y',
          emergencyType: 'TRAUMA',
          priority: 'HIGH',
          status: 'SEARCHING',
          latitude: 30.0444,
          longitude: 31.2357,
          createdAt: '2026-11-26T15:55:00Z',
          assignedResponderCount: 0,
          triagePriority: 'YELLOW',
          notesSummary: 'A11y probe incident',
        },
      ],
      responders: [],
      hospitals: [],
      aeds: [],
      ambulances: [],
    };
    comp.ngOnChanges({
      feed: { currentValue: comp.feed, previousValue: null, firstChange: true, isFirstChange: () => true },
    });
    fixture.detectChanges();

    const el = fixture.nativeElement as HTMLElement;
    const region = el.querySelector('.map-canvas-wrap[role="region"]');
    const svg = el.querySelector('svg.spatial-svg');
    expect(region).toBeTruthy();
    expect(svg?.getAttribute('role')).toBe('group');
    expect(el.querySelectorAll('.map-marker-btn .marker-focus-ring').length).toBe(1);

    // Extreme pointer pan must clamp within bounds
    const maxPanX = Math.max(240, MAP_WIDTH * 0.65 * comp.zoom);
    const maxPanY = Math.max(160, MAP_HEIGHT * 0.65 * comp.zoom);
    comp.onPointerDown({ clientX: 0, clientY: 0, target: svg } as unknown as PointerEvent);
    comp.onPointerMove({ clientX: 50000, clientY: -50000 } as unknown as PointerEvent);
    comp.onPointerUp();
    expect(comp.panX).toBe(maxPanX);
    expect(comp.panY).toBe(-maxPanY);

    // Keyboard pan also clamps
    for (let i = 0; i < 30; i++) {
      comp.onKeyDown(new KeyboardEvent('keydown', { key: 'ArrowLeft' }));
    }
    expect(comp.panX).toBe(maxPanX);

    // Open drawer and close via Escape
    comp.selectMarker(comp.plottedMarkers[0], false);
    fixture.detectChanges();
    expect(el.querySelector('.map-drawer')).toBeTruthy();
    comp.onKeyDown(new KeyboardEvent('keydown', { key: 'Escape' }));
    fixture.detectChanges();
    expect(el.querySelector('.map-drawer')).toBeNull();

    // Switch component language to Arabic
    fixture.componentRef.setInput('lang', 'ar');
    fixture.detectChanges();
    expect(el.textContent).toContain(R5_PROTOTYPE_DISCLAIMER_AR);
    expect(el.textContent).toContain('الخريطة المكانية المباشرة للعمليات');
  });
});
