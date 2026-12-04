import {
  AfterViewInit,
  Component,
  ElementRef,
  EventEmitter,
  Input,
  OnChanges,
  OnDestroy,
  Output,
  SimpleChanges,
  ViewChild,
  signal,
} from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import * as L from 'leaflet';
import {
  AedMarker,
  AmbulanceMarker,
  AppLang,
  DEFAULT_MAP_FILTERS,
  HospitalItem,
  MapActiveRoute,
  MapBloodBankMarker,
  MapFeedResponse,
  MapFilterState,
  MapIncidentMarker,
  MapLaboratoryMarker,
  MapPharmacyMarker,
  MapProviderMarker,
  MapResponderMarker,
  MapRouteResponse,
  R5_PROTOTYPE_DISCLAIMER,
  R5_PROTOTYPE_DISCLAIMER_AR,
} from '../../core/ecc.models';
import { ECC_I18N, EccStrings, translateEnum } from '../../core/i18n';

export const MAP_WIDTH = 900;
export const MAP_HEIGHT = 560;
export const MAP_PADDING = 52;

export const CAIRO_DEFAULT_BOUNDS: GeoBounds = {
  minLat: 29.95,
  maxLat: 30.12,
  minLon: 31.14,
  maxLon: 31.34,
};

export interface GeoBounds {
  minLat: number;
  maxLat: number;
  minLon: number;
  maxLon: number;
}

export interface ProjectionContext {
  bounds: GeoBounds;
  centerLat: number;
  centerLon: number;
  cosLat: number;
  scale: number;
}

export type MarkerKind =
  | 'incident'
  | 'responder'
  | 'hospital'
  | 'aed'
  | 'ambulance'
  | 'pharmacy'
  | 'bloodBank'
  | 'laboratory'
  | 'provider';

export interface PlottedMarker {
  key: string;
  kind: MarkerKind;
  id: string;
  label: string;
  sublabel: string;
  latitude: number;
  longitude: number;
  baseX: number;
  baseY: number;
  x: number;
  y: number;
  clustered: boolean;
  color: string;
  incident?: MapIncidentMarker;
  responder?: MapResponderMarker;
  hospital?: HospitalItem;
  aed?: AedMarker;
  ambulance?: AmbulanceMarker;
  pharmacy?: MapPharmacyMarker;
  bloodBank?: MapBloodBankMarker;
  laboratory?: MapLaboratoryMarker;
  provider?: MapProviderMarker;
}

export interface PlottedRouteLine {
  key: string;
  label: string;
  pointsAttr: string;
  distanceKm: string;
  etaMin: number;
  color: string;
}

export function isValidCoordinate(lat: unknown, lon: unknown): boolean {
  return (
    typeof lat === 'number' &&
    typeof lon === 'number' &&
    Number.isFinite(lat) &&
    Number.isFinite(lon) &&
    lat >= -90 &&
    lat <= 90 &&
    lon >= -180 &&
    lon <= 180
  );
}

export function computeBoundsWithPadding(
  points: ReadonlyArray<{ latitude: number; longitude: number }>,
  fallback: GeoBounds = CAIRO_DEFAULT_BOUNDS,
): GeoBounds {
  if (points.length === 0) return { ...fallback };

  let minLat = Infinity;
  let maxLat = -Infinity;
  let minLon = Infinity;
  let maxLon = -Infinity;

  for (const pt of points) {
    if (pt.latitude < minLat) minLat = pt.latitude;
    if (pt.latitude > maxLat) maxLat = pt.latitude;
    if (pt.longitude < minLon) minLon = pt.longitude;
    if (pt.longitude > maxLon) maxLon = pt.longitude;
  }

  if (maxLat - minLat < 0.02) {
    const midLat = (minLat + maxLat) / 2;
    minLat = midLat - 0.015;
    maxLat = midLat + 0.015;
  }
  if (maxLon - minLon < 0.02) {
    const midLon = (minLon + maxLon) / 2;
    minLon = midLon - 0.015;
    maxLon = midLon + 0.015;
  }

  const latPad = (maxLat - minLat) * 0.14;
  const lonPad = (maxLon - minLon) * 0.14;

  return {
    minLat: minLat - latPad,
    maxLat: maxLat + latPad,
    minLon: minLon - lonPad,
    maxLon: maxLon + lonPad,
  };
}

export function createProjection(bounds: GeoBounds): ProjectionContext {
  const centerLat = (bounds.minLat + bounds.maxLat) / 2;
  const centerLon = (bounds.minLon + bounds.maxLon) / 2;
  const cosLat = Math.max(0.2, Math.cos((centerLat * Math.PI) / 180));
  const lonSpan = Math.max(0.005, (bounds.maxLon - bounds.minLon) * cosLat);
  const latSpan = Math.max(0.005, bounds.maxLat - bounds.minLat);

  const usableW = MAP_WIDTH - MAP_PADDING * 2;
  const usableH = MAP_HEIGHT - MAP_PADDING * 2;
  const scale = Math.min(usableW / lonSpan, usableH / latSpan);

  return { bounds, centerLat, centerLon, cosLat, scale };
}

export function projectCoordinate(
  lat: number,
  lon: number,
  proj: ProjectionContext,
): { x: number; y: number } {
  const x = MAP_WIDTH / 2 + (lon - proj.centerLon) * proj.cosLat * proj.scale;
  const y = MAP_HEIGHT / 2 - (lat - proj.centerLat) * proj.scale;
  return { x, y };
}

export function applyDeterministicOverlapOffsets<
  T extends { key: string; baseX: number; baseY: number; x: number; y: number; clustered: boolean },
>(items: T[]): T[] {
  const sorted = [...items].sort((a, b) => a.key.localeCompare(b.key));
  const buckets = new Map<string, T[]>();

  for (const item of sorted) {
    const bucketKey = `${Math.round(item.baseX / 10)}:${Math.round(item.baseY / 10)}`;
    const group = buckets.get(bucketKey);
    if (group) {
      group.push(item);
    } else {
      buckets.set(bucketKey, [item]);
    }
  }

  for (const group of buckets.values()) {
    if (group.length <= 1) continue;
    group.forEach((item, index) => {
      const ring = Math.floor(index / 8);
      const countInRing = Math.min(8, group.length - ring * 8);
      const posInRing = index % 8;
      const angle = (2 * Math.PI * posInRing) / countInRing - Math.PI / 2;
      const radius = 16 + ring * 11;
      item.x = item.baseX + Math.cos(angle) * radius;
      item.y = item.baseY + Math.sin(angle) * radius;
      item.clustered = true;
    });
  }

  return sorted;
}

const NILE_RIVER_POINTS: ReadonlyArray<{ lat: number; lon: number }> = [
  { lat: 29.93, lon: 31.246 },
  { lat: 29.97, lon: 31.236 },
  { lat: 30.01, lon: 31.229 },
  { lat: 30.035, lon: 31.228 },
  { lat: 30.052, lon: 31.232 },
  { lat: 30.072, lon: 31.235 },
  { lat: 30.105, lon: 31.239 },
  { lat: 30.145, lon: 31.244 },
];

function isHeadlessMapEnvironment(): boolean {
  if (typeof window === 'undefined' || typeof document === 'undefined') return true;
  if (typeof navigator !== 'undefined' && /jsdom/i.test(navigator.userAgent ?? '')) return true;
  if (typeof process !== 'undefined' && process.env && (process.env['VITEST'] || process.env['NODE_ENV'] === 'test')) {
    return true;
  }
  return false;
}

@Component({
  selector: 'app-spatial-map',
  standalone: true,
  imports: [CommonModule, FormsModule],
  templateUrl: './spatial-map.component.html',
  styleUrl: './spatial-map.component.css',
})
export class SpatialMapComponent implements OnChanges, AfterViewInit, OnDestroy {
  @Input() feed: MapFeedResponse | null = null;
  @Input() filters: MapFilterState = { ...DEFAULT_MAP_FILTERS };
  @Input() loading = false;
  @Input() errorMessage: string | null = null;
  @Input() canDispatch = false;
  @Input() selectedIncidentId: string | null = null;
  @Input() activeRoute: MapRouteResponse | null = null;
  @Input() lang: AppLang = 'en';

  @Output() filtersChange = new EventEmitter<MapFilterState>();
  @Output() refreshRequested = new EventEmitter<void>();
  @Output() inspectSmartEr = new EventEmitter<string>();
  @Output() openDispatch = new EventEmitter<string>();
  @Output() routeRequested = new EventEmitter<{
    fromLat: number;
    fromLon: number;
    toLat: number;
    toLon: number;
    label?: string;
  }>();
  @Output() routeCleared = new EventEmitter<void>();

  @ViewChild('mapSvg') mapSvgRef?: ElementRef<SVGSVGElement>;
  @ViewChild('leafletHost') leafletHostRef?: ElementRef<HTMLDivElement>;
  @ViewChild('drawerPanel') drawerPanelRef?: ElementRef<HTMLElement>;

  readonly mapWidth = MAP_WIDTH;
  readonly mapHeight = MAP_HEIGHT;
  readonly fallbackDisclaimer = R5_PROTOTYPE_DISCLAIMER;
  readonly headlessEnv = isHeadlessMapEnvironment();

  readonly useFallbackSvgSig = signal<boolean>(this.headlessEnv);
  readonly geoErrorSig = signal<string | null>(null);
  readonly userLocationSig = signal<{ latitude: number; longitude: number } | null>(null);

  get t(): EccStrings {
    return ECC_I18N[this.lang];
  }

  get useFallbackSvg(): boolean {
    return this.useFallbackSvgSig();
  }

  draftFilters: MapFilterState = { ...DEFAULT_MAP_FILTERS };
  private readonly zoomSig = signal<number>(1);
  private readonly panXSig = signal<number>(0);
  private readonly panYSig = signal<number>(0);
  private readonly forceCairoDefaultBoundsSig = signal<boolean>(false);
  private readonly selectedMarkerKeySig = signal<string | null>(null);

  private readonly plottedMarkersSig = signal<PlottedMarker[]>([]);
  private readonly plottedRoutesSig = signal<PlottedRouteLine[]>([]);
  private readonly projectionSig = signal<ProjectionContext>(createProjection(CAIRO_DEFAULT_BOUNDS));
  private readonly skippedNullCoordCountSig = signal<number>(0);

  private leafletMap: L.Map | null = null;
  private leafletMarkersLayer: L.LayerGroup | null = null;
  private leafletRoutesLayer: L.LayerGroup | null = null;

  get zoom(): number {
    return this.zoomSig();
  }
  get panX(): number {
    return this.panXSig();
  }
  get panY(): number {
    return this.panYSig();
  }
  get forceCairoDefaultBounds(): boolean {
    return this.forceCairoDefaultBoundsSig();
  }
  get selectedMarkerKey(): string | null {
    return this.selectedMarkerKeySig();
  }
  get plottedMarkers(): PlottedMarker[] {
    return this.plottedMarkersSig();
  }
  get plottedRoutes(): PlottedRouteLine[] {
    return this.plottedRoutesSig();
  }
  get projection(): ProjectionContext {
    return this.projectionSig();
  }
  get skippedNullCoordCount(): number {
    return this.skippedNullCoordCountSig();
  }

  private isDragging = false;
  private dragStartClientX = 0;
  private dragStartClientY = 0;
  private dragStartPanX = 0;
  private dragStartPanY = 0;
  private lastMarkerTriggerEl: HTMLElement | SVGElement | null = null;

  ngAfterViewInit(): void {
    if (!this.useFallbackSvgSig()) {
      this.initLeaflet();
    }
  }

  ngOnDestroy(): void {
    this.destroyLeaflet();
  }

  ngOnChanges(changes: SimpleChanges): void {
    if (changes['filters']) {
      this.draftFilters = { ...DEFAULT_MAP_FILTERS, ...this.filters };
    }
    if (changes['feed'] || changes['filters'] || changes['activeRoute'] || changes['lang']) {
      this.recomputePlot();
      if (!this.useFallbackSvgSig()) {
        this.syncLeafletLayers();
      }
    }
    if (changes['selectedIncidentId'] && this.selectedIncidentId) {
      const targetKey = `incident:${this.selectedIncidentId}`;
      const match = this.plottedMarkers.find((m) => m.key === targetKey);
      if (match) {
        this.selectedMarkerKeySig.set(targetKey);
        if (this.leafletMap && !this.useFallbackSvgSig()) {
          this.leafletMap.setView([match.latitude, match.longitude], Math.max(this.leafletMap.getZoom(), 14));
        }
      }
    }
  }

  labelFor(code: unknown): string {
    return translateEnum(this.lang, code);
  }

  toggleMapRenderer(): void {
    const nextFallback = !this.useFallbackSvgSig();
    this.useFallbackSvgSig.set(nextFallback);
    if (nextFallback) {
      this.destroyLeaflet();
    } else if (!this.headlessEnv) {
      queueMicrotask(() => this.initLeaflet());
    }
  }

  locateMe(): void {
    this.geoErrorSig.set(null);
    if (typeof navigator === 'undefined' || !navigator.geolocation) {
      this.geoErrorSig.set(this.t.mapGeoDenied);
      return;
    }
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        const coords = { latitude: pos.coords.latitude, longitude: pos.coords.longitude };
        this.userLocationSig.set(coords);
        if (this.leafletMap && !this.useFallbackSvgSig()) {
          this.leafletMap.setView([coords.latitude, coords.longitude], 14);
          this.syncLeafletLayers();
        }
      },
      () => {
        this.geoErrorSig.set(this.t.mapGeoDenied);
      },
      { enableHighAccuracy: true, timeout: 8000 },
    );
  }

  requestRouteToMarker(marker: PlottedMarker): void {
    const userPos = this.userLocationSig();
    const firstIncident = this.feed?.incidents?.[0];
    const origin = userPos
      ? { lat: userPos.latitude, lon: userPos.longitude }
      : firstIncident && isValidCoordinate(firstIncident.latitude, firstIncident.longitude)
        ? { lat: firstIncident.latitude, lon: firstIncident.longitude }
        : { lat: 30.0444, lon: 31.2357 };

    this.routeRequested.emit({
      fromLat: origin.lat,
      fromLon: origin.lon,
      toLat: marker.latitude,
      toLon: marker.longitude,
      label: marker.label,
    });
  }

  get selectedMarker(): PlottedMarker | null {
    const key = this.selectedMarkerKeySig();
    if (!key) return null;
    return this.plottedMarkersSig().find((m) => m.key === key) ?? null;
  }

  get activeDisclaimer(): string {
    if (this.lang === 'ar') {
      return R5_PROTOTYPE_DISCLAIMER_AR;
    }
    return this.feed?.prototypeDisclaimer || this.fallbackDisclaimer;
  }

  get worldTransform(): string {
    const cx = this.mapWidth / 2;
    const cy = this.mapHeight / 2;
    return `translate(${cx + this.panX}, ${cy + this.panY}) scale(${this.zoom}) translate(${-cx}, ${-cy})`;
  }

  get nileRiverPath(): string {
    const pts = NILE_RIVER_POINTS.map((p) => projectCoordinate(p.lat, p.lon, this.projection));
    if (pts.length === 0) return '';
    return pts.map((p, i) => `${i === 0 ? 'M' : 'L'} ${p.x.toFixed(1)} ${p.y.toFixed(1)}`).join(' ');
  }

  get gridLines(): {
    latLines: Array<{ y: number; label: string }>;
    lonLines: Array<{ x: number; label: string }>;
  } {
    const b = this.projection.bounds;
    const latLines: Array<{ y: number; label: string }> = [];
    const lonLines: Array<{ x: number; label: string }> = [];
    const steps = 4;
    for (let i = 1; i <= steps; i++) {
      const lat = b.minLat + ((b.maxLat - b.minLat) * i) / (steps + 1);
      const lon = b.minLon + ((b.maxLon - b.minLon) * i) / (steps + 1);
      const py = projectCoordinate(lat, this.projection.centerLon, this.projection).y;
      const px = projectCoordinate(this.projection.centerLat, lon, this.projection).x;
      latLines.push({ y: py, label: lat.toFixed(3) + '°N' });
      lonLines.push({ x: px, label: lon.toFixed(3) + '°E' });
    }
    return { latLines, lonLines };
  }

  get scaleBar(): { widthPx: number; label: string } {
    const pixelsPerKm = Math.max(1, (this.projection.scale * this.zoom) / 111.32);
    const candidatesKm = [0.25, 0.5, 1, 2, 5, 10, 25, 50];
    let chosenKm = candidatesKm[2];
    for (const km of candidatesKm) {
      const px = km * pixelsPerKm;
      if (px >= 48 && px <= 135) {
        chosenKm = km;
        break;
      }
      if (px < 135) chosenKm = km;
    }
    const widthPx = Math.max(36, Math.min(145, Math.round(chosenKm * pixelsPerKm)));
    return {
      widthPx,
      label: chosenKm < 1 ? `${Math.round(chosenKm * 1000)} m` : `${chosenKm} km`,
    };
  }

  get countSummary(): {
    incidents: number;
    responders: number;
    hospitals: number;
    aeds: number;
    ambulances: number;
    pharmacies: number;
    bloodBanks: number;
    laboratories: number;
    providers: number;
    routes: number;
  } {
    return {
      incidents: this.feed?.incidents?.length ?? 0,
      responders: this.feed?.responders?.length ?? 0,
      hospitals: this.feed?.hospitals?.length ?? 0,
      aeds: this.feed?.aeds?.length ?? 0,
      ambulances: this.feed?.ambulances?.length ?? 0,
      pharmacies: this.feed?.pharmacies?.length ?? 0,
      bloodBanks: this.feed?.bloodBanks?.length ?? 0,
      laboratories: this.feed?.laboratories?.length ?? 0,
      providers: this.feed?.medicalProviders?.length ?? 0,
      routes: (this.feed?.routes?.length ?? 0) + (this.activeRoute ? 1 : 0),
    };
  }

  onFilterChanged(): void {
    this.forceCairoDefaultBoundsSig.set(false);
    this.filtersChange.emit({ ...this.draftFilters });
  }

  toggleLayer(
    key:
      | 'includeIncidents'
      | 'includeResponders'
      | 'includeHospitals'
      | 'includeAeds'
      | 'includeAmbulances'
      | 'includePharmacies'
      | 'includeBloodBanks'
      | 'includeLaboratories'
      | 'includeProviders'
      | 'includeRoutes',
  ): void {
    this.draftFilters = {
      ...this.draftFilters,
      [key]: !this.draftFilters[key],
    };
    this.onFilterChanged();
  }

  clearFilters(): void {
    this.draftFilters = { ...DEFAULT_MAP_FILTERS };
    this.forceCairoDefaultBoundsSig.set(false);
    this.filtersChange.emit({ ...this.draftFilters });
  }

  zoomIn(): void {
    if (this.leafletMap && !this.useFallbackSvgSig()) {
      this.leafletMap.zoomIn();
      return;
    }
    this.zoomSig.set(Math.min(8, Number((this.zoomSig() * 1.35).toFixed(2))));
  }

  zoomOut(): void {
    if (this.leafletMap && !this.useFallbackSvgSig()) {
      this.leafletMap.zoomOut();
      return;
    }
    this.zoomSig.set(Math.max(0.5, Number((this.zoomSig() / 1.35).toFixed(2))));
    const clamped = this.clampPan(this.panXSig(), this.panYSig());
    this.panXSig.set(clamped.x);
    this.panYSig.set(clamped.y);
  }

  private clampPan(x: number, y: number): { x: number; y: number } {
    const z = this.zoomSig();
    const maxPanX = Math.max(240, MAP_WIDTH * 0.65 * z);
    const maxPanY = Math.max(160, MAP_HEIGHT * 0.65 * z);
    return {
      x: Math.max(-maxPanX, Math.min(maxPanX, x)),
      y: Math.max(-maxPanY, Math.min(maxPanY, y)),
    };
  }

  fitAll(): void {
    this.forceCairoDefaultBoundsSig.set(false);
    this.zoomSig.set(1);
    this.panXSig.set(0);
    this.panYSig.set(0);
    this.recomputePlot();
    if (this.leafletMap && !this.useFallbackSvgSig()) {
      const markers = this.plottedMarkersSig();
      if (markers.length > 0) {
        const bounds = L.latLngBounds(markers.map((m) => [m.latitude, m.longitude] as [number, number]));
        this.leafletMap.fitBounds(bounds.pad(0.15));
      }
    }
  }

  resetCairoCenter(): void {
    this.forceCairoDefaultBoundsSig.set(true);
    this.zoomSig.set(1);
    this.panXSig.set(0);
    this.panYSig.set(0);
    this.recomputePlot();
    if (this.leafletMap && !this.useFallbackSvgSig()) {
      this.leafletMap.setView([30.0444, 31.2357], 12);
    }
  }

  onWheel(event: WheelEvent): void {
    event.preventDefault();
    if (event.deltaY < 0) {
      this.zoomIn();
    } else {
      this.zoomOut();
    }
  }

  onPointerDown(event: PointerEvent): void {
    const target = event.target as HTMLElement | null;
    if (target?.closest('.map-marker-btn')) return;
    this.isDragging = true;
    this.dragStartClientX = event.clientX;
    this.dragStartClientY = event.clientY;
    this.dragStartPanX = this.panXSig();
    this.dragStartPanY = this.panYSig();
  }

  onPointerMove(event: PointerEvent): void {
    if (!this.isDragging) return;
    const clamped = this.clampPan(
      this.dragStartPanX + (event.clientX - this.dragStartClientX),
      this.dragStartPanY + (event.clientY - this.dragStartClientY),
    );
    this.panXSig.set(clamped.x);
    this.panYSig.set(clamped.y);
  }

  onPointerUp(): void {
    this.isDragging = false;
  }

  onKeyDown(event: KeyboardEvent): void {
    switch (event.key) {
      case '+':
      case '=':
        event.preventDefault();
        this.zoomIn();
        break;
      case '-':
      case '_':
        event.preventDefault();
        this.zoomOut();
        break;
      case 'ArrowLeft': {
        event.preventDefault();
        const clamped = this.clampPan(this.panXSig() + 35, this.panYSig());
        this.panXSig.set(clamped.x);
        break;
      }
      case 'ArrowRight': {
        event.preventDefault();
        const clamped = this.clampPan(this.panXSig() - 35, this.panYSig());
        this.panXSig.set(clamped.x);
        break;
      }
      case 'ArrowUp': {
        event.preventDefault();
        const clamped = this.clampPan(this.panXSig(), this.panYSig() + 35);
        this.panYSig.set(clamped.y);
        break;
      }
      case 'ArrowDown': {
        event.preventDefault();
        const clamped = this.clampPan(this.panXSig(), this.panYSig() - 35);
        this.panYSig.set(clamped.y);
        break;
      }
      case '0':
        event.preventDefault();
        this.fitAll();
        break;
      case 'Escape':
        if (this.selectedMarker !== null) {
          event.preventDefault();
          event.stopPropagation();
          this.closeDrawer(true);
        }
        break;
    }
  }

  onEscapeKey(event?: Event): void {
    if (this.selectedMarker !== null) {
      event?.preventDefault();
      this.closeDrawer(true);
    }
  }

  selectMarker(marker: PlottedMarker, focusDrawer = false): void {
    if (typeof document !== 'undefined') {
      const active = document.activeElement;
      if (active instanceof HTMLElement || active instanceof SVGElement) {
        this.lastMarkerTriggerEl = active;
      }
    }
    this.selectedMarkerKeySig.set(marker.key);
    if (focusDrawer) {
      queueMicrotask(() => {
        this.drawerPanelRef?.nativeElement?.focus?.();
      });
    }
  }

  closeDrawer(restoreFocus = true): void {
    this.selectedMarkerKeySig.set(null);
    if (restoreFocus) {
      const target =
        this.lastMarkerTriggerEl && this.lastMarkerTriggerEl.isConnected
          ? this.lastMarkerTriggerEl
          : this.mapSvgRef?.nativeElement;
      queueMicrotask(() => {
        target?.focus?.();
      });
    }
    this.lastMarkerTriggerEl = null;
  }

  incidentColor(priority: string): string {
    const p = priority.toUpperCase();
    if (p === 'CRITICAL') return '#dc2626';
    if (p === 'HIGH') return '#f59e0b';
    if (p === 'STANDARD') return '#2563eb';
    return '#64748b';
  }

  hospitalColor(congestion: number | null): string {
    if (congestion == null) return '#1769aa';
    if (congestion >= 75) return '#dc2626';
    if (congestion >= 45) return '#d97706';
    return '#1769aa';
  }

  private initLeaflet(): void {
    const host = this.leafletHostRef?.nativeElement;
    if (!host || this.leafletMap) return;
    try {
      const map = L.map(host, {
        center: [30.0444, 31.2357],
        zoom: 12,
        zoomControl: false,
      });
      L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', {
        maxZoom: 19,
        attribution: '© OpenStreetMap contributors',
      }).addTo(map);
      this.leafletMarkersLayer = L.layerGroup().addTo(map);
      this.leafletRoutesLayer = L.layerGroup().addTo(map);
      this.leafletMap = map;
      this.syncLeafletLayers();
    } catch {
      this.useFallbackSvgSig.set(true);
    }
  }

  private destroyLeaflet(): void {
    if (this.leafletMap) {
      this.leafletMap.remove();
      this.leafletMap = null;
      this.leafletMarkersLayer = null;
      this.leafletRoutesLayer = null;
    }
  }

  private syncLeafletLayers(): void {
    if (!this.leafletMap || !this.leafletMarkersLayer || !this.leafletRoutesLayer) return;
    this.leafletMarkersLayer.clearLayers();
    this.leafletRoutesLayer.clearLayers();

    for (const m of this.plottedMarkersSig()) {
      const icon = L.divIcon({
        className: 'sa-leaflet-pin',
        html: `<div style="background:${m.color};color:#fff;width:26px;height:26px;border-radius:50%;border:2px solid #fff;display:flex;align-items:center;justify-content:center;font-weight:800;font-size:11px;box-shadow:0 2px 6px rgba(0,0,0,.35)">${this.glyphFor(m.kind)}</div>`,
        iconSize: [26, 26],
        iconAnchor: [13, 13],
      });
      const marker = L.marker([m.latitude, m.longitude], { icon });
      marker.bindTooltip(`${m.label} (${m.sublabel})`);
      marker.on('click', () => this.selectMarker(m));
      marker.addTo(this.leafletMarkersLayer);
    }

    const userPos = this.userLocationSig();
    if (userPos) {
      L.circleMarker([userPos.latitude, userPos.longitude], {
        radius: 8,
        color: '#2563eb',
        fillColor: '#60a5fa',
        fillOpacity: 0.9,
        weight: 2,
      })
        .bindTooltip(this.t.mapLocateMe)
        .addTo(this.leafletMarkersLayer);
    }

    const drawRoute = (coords: number[][], color: string, label: string) => {
      const latLngs = coords
        .filter((c) => Array.isArray(c) && c.length >= 2)
        .map((c) => [c[0], c[1]] as [number, number]);
      if (latLngs.length >= 2) {
        L.polyline(latLngs, { color, weight: 4, opacity: 0.85 })
          .bindTooltip(label)
          .addTo(this.leafletRoutesLayer!);
      }
    };

    for (const r of this.feed?.routes ?? []) {
      drawRoute(r.coordinates, '#0ea5e9', `${r.label} (${Math.round(r.estimatedDurationSeconds / 60)} min)`);
    }
    if (this.activeRoute) {
      drawRoute(
        this.activeRoute.coordinates,
        '#f97316',
        `${(this.activeRoute.distanceMeters / 1000).toFixed(1)} km • ${Math.round(this.activeRoute.estimatedDurationSeconds / 60)} min`,
      );
    }
  }

  private glyphFor(kind: MarkerKind): string {
    switch (kind) {
      case 'incident':
        return '!';
      case 'responder':
        return 'R';
      case 'hospital':
        return '+';
      case 'aed':
        return '⚡';
      case 'ambulance':
        return 'A';
      case 'pharmacy':
        return 'Rx';
      case 'bloodBank':
        return 'B';
      case 'laboratory':
        return 'L';
      case 'provider':
        return 'D';
    }
  }

  private recomputePlot(): void {
    const rawPoints: Array<{ latitude: number; longitude: number }> = [];
    let skipped = 0;

    const feed = this.feed;
    if (feed) {
      for (const inc of feed.incidents ?? []) {
        if (isValidCoordinate(inc.latitude, inc.longitude)) {
          rawPoints.push({ latitude: inc.latitude, longitude: inc.longitude });
        } else {
          skipped++;
        }
      }
      for (const resp of feed.responders ?? []) {
        if (isValidCoordinate(resp.latitude, resp.longitude)) {
          rawPoints.push({ latitude: resp.latitude!, longitude: resp.longitude! });
        } else {
          skipped++;
        }
      }
      for (const h of feed.hospitals ?? []) {
        if (isValidCoordinate(h.latitude, h.longitude)) {
          rawPoints.push({ latitude: h.latitude, longitude: h.longitude });
        } else {
          skipped++;
        }
      }
      for (const aed of feed.aeds ?? []) {
        if (isValidCoordinate(aed.latitude, aed.longitude)) {
          rawPoints.push({ latitude: aed.latitude, longitude: aed.longitude });
        } else {
          skipped++;
        }
      }
      for (const amb of feed.ambulances ?? []) {
        if (isValidCoordinate(amb.latitude, amb.longitude)) {
          rawPoints.push({ latitude: amb.latitude!, longitude: amb.longitude! });
        } else {
          skipped++;
        }
      }
      for (const ph of feed.pharmacies ?? []) {
        if (isValidCoordinate(ph.latitude, ph.longitude)) {
          rawPoints.push({ latitude: ph.latitude, longitude: ph.longitude });
        } else {
          skipped++;
        }
      }
      for (const bb of feed.bloodBanks ?? []) {
        if (isValidCoordinate(bb.latitude, bb.longitude)) {
          rawPoints.push({ latitude: bb.latitude, longitude: bb.longitude });
        } else {
          skipped++;
        }
      }
      for (const lab of feed.laboratories ?? []) {
        if (isValidCoordinate(lab.latitude, lab.longitude)) {
          rawPoints.push({ latitude: lab.latitude, longitude: lab.longitude });
        } else {
          skipped++;
        }
      }
      for (const doc of feed.medicalProviders ?? []) {
        if (isValidCoordinate(doc.latitude, doc.longitude)) {
          rawPoints.push({ latitude: doc.latitude, longitude: doc.longitude });
        } else {
          skipped++;
        }
      }
    }

    this.skippedNullCoordCountSig.set(skipped);
    const bounds = this.forceCairoDefaultBoundsSig()
      ? { ...CAIRO_DEFAULT_BOUNDS }
      : computeBoundsWithPadding(rawPoints, CAIRO_DEFAULT_BOUNDS);
    const nextProj = createProjection(bounds);
    this.projectionSig.set(nextProj);

    const markers: PlottedMarker[] = [];

    if (feed) {
      for (const inc of feed.incidents ?? []) {
        if (!isValidCoordinate(inc.latitude, inc.longitude)) continue;
        const pt = projectCoordinate(inc.latitude, inc.longitude, nextProj);
        markers.push({
          key: `incident:${inc.id}`,
          kind: 'incident',
          id: inc.id,
          label: `${this.labelFor(inc.emergencyType)} (${this.labelFor(inc.priority)})`,
          sublabel: this.labelFor(inc.status),
          latitude: inc.latitude,
          longitude: inc.longitude,
          baseX: pt.x,
          baseY: pt.y,
          x: pt.x,
          y: pt.y,
          clustered: false,
          color: this.incidentColor(inc.priority),
          incident: inc,
        });
      }

      for (const resp of feed.responders ?? []) {
        if (!isValidCoordinate(resp.latitude, resp.longitude)) continue;
        const lat = resp.latitude!;
        const lon = resp.longitude!;
        const pt = projectCoordinate(lat, lon, nextProj);
        const color = resp.activeMissionId
          ? '#0d9488'
          : resp.available
            ? '#10b981'
            : '#94a3b8';
        markers.push({
          key: `responder:${resp.volunteerId}`,
          kind: 'responder',
          id: resp.volunteerId,
          label: resp.displayName,
          sublabel: resp.activeMissionId
            ? this.t.activeMission
            : resp.available
              ? this.t.available
              : this.labelFor('OFFLINE'),
          latitude: lat,
          longitude: lon,
          baseX: pt.x,
          baseY: pt.y,
          x: pt.x,
          y: pt.y,
          clustered: false,
          color,
          responder: resp,
        });
      }

      for (const h of feed.hospitals ?? []) {
        if (!isValidCoordinate(h.latitude, h.longitude)) continue;
        const pt = projectCoordinate(h.latitude, h.longitude, nextProj);
        markers.push({
          key: `hospital:${h.id}`,
          kind: 'hospital',
          id: h.id,
          label: h.name,
          sublabel: `${h.estimatedCongestion ?? '—'}%`,
          latitude: h.latitude,
          longitude: h.longitude,
          baseX: pt.x,
          baseY: pt.y,
          x: pt.x,
          y: pt.y,
          clustered: false,
          color: this.hospitalColor(h.estimatedCongestion),
          hospital: h,
        });
      }

      for (const aed of feed.aeds ?? []) {
        if (!isValidCoordinate(aed.latitude, aed.longitude)) continue;
        const pt = projectCoordinate(aed.latitude, aed.longitude, nextProj);
        markers.push({
          key: `aed:${aed.id}`,
          kind: 'aed',
          id: aed.id,
          label: aed.label,
          sublabel: this.labelFor(aed.availabilityStatus),
          latitude: aed.latitude,
          longitude: aed.longitude,
          baseX: pt.x,
          baseY: pt.y,
          x: pt.x,
          y: pt.y,
          clustered: false,
          color: '#7c3aed',
          aed,
        });
      }

      for (const amb of feed.ambulances ?? []) {
        if (!isValidCoordinate(amb.latitude, amb.longitude)) continue;
        const lat = amb.latitude!;
        const lon = amb.longitude!;
        const pt = projectCoordinate(lat, lon, nextProj);
        markers.push({
          key: `ambulance:${amb.id}`,
          kind: 'ambulance',
          id: amb.id,
          label: amb.callSign,
          sublabel: this.labelFor(amb.status),
          latitude: lat,
          longitude: lon,
          baseX: pt.x,
          baseY: pt.y,
          x: pt.x,
          y: pt.y,
          clustered: false,
          color: '#ea580c',
          ambulance: amb,
        });
      }

      for (const ph of feed.pharmacies ?? []) {
        if (!isValidCoordinate(ph.latitude, ph.longitude)) continue;
        const pt = projectCoordinate(ph.latitude, ph.longitude, nextProj);
        markers.push({
          key: `pharmacy:${ph.id}`,
          kind: 'pharmacy',
          id: ph.id,
          label: ph.name,
          sublabel: ph.openingHours ?? ph.address,
          latitude: ph.latitude,
          longitude: ph.longitude,
          baseX: pt.x,
          baseY: pt.y,
          x: pt.x,
          y: pt.y,
          clustered: false,
          color: '#059669',
          pharmacy: ph,
        });
      }

      for (const bb of feed.bloodBanks ?? []) {
        if (!isValidCoordinate(bb.latitude, bb.longitude)) continue;
        const pt = projectCoordinate(bb.latitude, bb.longitude, nextProj);
        markers.push({
          key: `bloodBank:${bb.id}`,
          kind: 'bloodBank',
          id: bb.id,
          label: bb.name,
          sublabel: bb.address,
          latitude: bb.latitude,
          longitude: bb.longitude,
          baseX: pt.x,
          baseY: pt.y,
          x: pt.x,
          y: pt.y,
          clustered: false,
          color: '#be123c',
          bloodBank: bb,
        });
      }

      for (const lab of feed.laboratories ?? []) {
        if (!isValidCoordinate(lab.latitude, lab.longitude)) continue;
        const pt = projectCoordinate(lab.latitude, lab.longitude, nextProj);
        markers.push({
          key: `laboratory:${lab.id}`,
          kind: 'laboratory',
          id: lab.id,
          label: lab.name,
          sublabel: lab.address,
          latitude: lab.latitude,
          longitude: lab.longitude,
          baseX: pt.x,
          baseY: pt.y,
          x: pt.x,
          y: pt.y,
          clustered: false,
          color: '#6366f1',
          laboratory: lab,
        });
      }

      for (const doc of feed.medicalProviders ?? []) {
        if (!isValidCoordinate(doc.latitude, doc.longitude)) continue;
        const pt = projectCoordinate(doc.latitude, doc.longitude, nextProj);
        markers.push({
          key: `provider:${doc.id}`,
          kind: 'provider',
          id: doc.id,
          label: doc.name,
          sublabel: doc.specialty ?? doc.providerType,
          latitude: doc.latitude,
          longitude: doc.longitude,
          baseX: pt.x,
          baseY: pt.y,
          x: pt.x,
          y: pt.y,
          clustered: false,
          color: '#0d9488',
          provider: doc,
        });
      }
    }

    const plotted = applyDeterministicOverlapOffsets(markers);
    this.plottedMarkersSig.set(plotted);

    const routeLines: PlottedRouteLine[] = [];
    const toPointsAttr = (coords: number[][]): string =>
      coords
        .filter((c) => Array.isArray(c) && c.length >= 2)
        .map((c) => {
          const p = projectCoordinate(c[0], c[1], nextProj);
          return `${p.x.toFixed(1)},${p.y.toFixed(1)}`;
        })
        .join(' ');

    (feed?.routes ?? []).forEach((r: MapActiveRoute, idx: number) => {
      const pts = toPointsAttr(r.coordinates);
      if (pts) {
        routeLines.push({
          key: `feed-route:${r.incidentId}:${idx}`,
          label: r.label,
          pointsAttr: pts,
          distanceKm: (r.distanceMeters / 1000).toFixed(1),
          etaMin: Math.max(1, Math.round(r.estimatedDurationSeconds / 60)),
          color: '#38bdf8',
        });
      }
    });
    if (this.activeRoute) {
      const pts = toPointsAttr(this.activeRoute.coordinates);
      if (pts) {
        routeLines.push({
          key: 'active-route',
          label: this.activeRoute.providerMode,
          pointsAttr: pts,
          distanceKm: (this.activeRoute.distanceMeters / 1000).toFixed(1),
          etaMin: Math.max(1, Math.round(this.activeRoute.estimatedDurationSeconds / 60)),
          color: '#fb923c',
        });
      }
    }
    this.plottedRoutesSig.set(routeLines);

    const selKey = this.selectedMarkerKeySig();
    if (selKey && !plotted.some((m) => m.key === selKey)) {
      this.selectedMarkerKeySig.set(null);
    }
  }
}
