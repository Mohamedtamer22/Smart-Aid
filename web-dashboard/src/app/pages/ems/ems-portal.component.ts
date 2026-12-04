import { Component, HostListener, OnDestroy, OnInit, computed, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { ActivatedRoute } from '@angular/router';
import { Subscription, forkJoin } from 'rxjs';
import { ResponderDispatchPanelComponent } from '../../components/responder-dispatch/responder-dispatch-panel.component';
import { AppStateService } from '../../core/app-state.service';
import { AuthService } from '../../core/auth.service';
import { EccApiService } from '../../core/ecc-api.service';
import {
  DispatchRecommendation,
  EmsIncidentDetail,
  HospitalItem,
  MapResponderMarker,
  ResponderAssignmentItem,
  DEFAULT_MAP_FILTERS,
  parseApiErrorMessage,
} from '../../core/ecc.models';
import {
  asPercent,
  formatCoords,
  formatTime,
  priorityClass,
  statusClass,
} from '../../core/format.utils';
import { translateEnum } from '../../core/i18n';
import { RealtimeService } from '../../core/realtime.service';

@Component({
  selector: 'app-ems-portal',
  standalone: true,
  imports: [CommonModule, FormsModule, ResponderDispatchPanelComponent],
  template: `
    <section class="kpi-grid">
      <div class="kpi-card accent-red">
        <div class="kpi-head">
          <div class="kpi-title">{{ appState.t().kpiActiveSos }}</div>
          <div class="kpi-icon red">!</div>
        </div>
        <div class="kpi-num">{{ emsDashboard()?.['activeIncidents'] ?? liveIncidents().length }}</div>
        <div class="kpi-meta">{{ appState.t().kpiCriticalPriority }} <strong>{{ emsDashboard()?.['criticalIncidents'] ?? 0 }}</strong></div>
      </div>

      <div class="kpi-card accent-blue">
        <div class="kpi-head">
          <div class="kpi-title">{{ appState.t().kpiHospitals }}</div>
          <div class="kpi-icon blue">+</div>
        </div>
        <div class="kpi-num">{{ hospitals().length }}</div>
        <div class="kpi-meta">{{ appState.t().kpiSmartErReady }}</div>
      </div>

      <div class="kpi-card accent-teal">
        <div class="kpi-head">
          <div class="kpi-title">{{ appState.t().kpiFleetAeds }}</div>
          <div class="kpi-icon teal">A</div>
        </div>
        <div class="kpi-num">{{ ambulances().length }} <span class="kpi-slash">/</span> {{ aeds().length }}</div>
        <div class="kpi-meta">{{ appState.t().kpiFleetMeta }}</div>
      </div>

      <div class="kpi-card accent-amber">
        <div class="kpi-head">
          <div class="kpi-title">{{ appState.t().kpiCareQueue }}</div>
          <div class="kpi-icon amber">H</div>
        </div>
        <div class="kpi-num">{{ handovers().length }}</div>
        <div class="kpi-meta">{{ appState.t().handoverTitle }}</div>
      </div>
    </section>

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>{{ appState.t().queueTitle }}</h2>
          <p class="panel-sub">{{ appState.t().queueSub }}</p>
        </div>
        <div class="panel-controls">
          <input
            type="search"
            class="search-input"
            [ngModel]="incidentFilter()"
            (ngModelChange)="incidentFilter.set($event)"
            [placeholder]="appState.t().filterIncidentsPlaceholder"
            [attr.aria-label]="appState.t().filterIncidentsPlaceholder"
          />
          <select class="search-input" style="min-width:140px" [ngModel]="statusFilter()" (ngModelChange)="statusFilter.set($event)" [attr.aria-label]="appState.t().statusLabel">
            <option value="">{{ appState.t().allActiveStatus }}</option>
            <option value="SEARCHING">{{ translateEnum(appState.lang(), 'SEARCHING') }}</option>
            <option value="RESPONDER_ASSIGNED">{{ translateEnum(appState.lang(), 'RESPONDER_ASSIGNED') }}</option>
            <option value="EMS_ASSIGNED">{{ translateEnum(appState.lang(), 'EMS_ASSIGNED') }}</option>
            <option value="AMBULANCE_ASSIGNED">{{ translateEnum(appState.lang(), 'AMBULANCE_ASSIGNED') }}</option>
            <option value="HOSPITAL_SELECTED">{{ translateEnum(appState.lang(), 'HOSPITAL_SELECTED') }}</option>
            <option value="IN_TRANSIT">{{ translateEnum(appState.lang(), 'IN_TRANSIT') }}</option>
            <option value="AT_HOSPITAL">{{ translateEnum(appState.lang(), 'AT_HOSPITAL') }}</option>
          </select>
          <span class="pill-live">
            <span class="pill-dot"></span>
            {{ liveIncidents().length }} {{ appState.t().activeCountSuffix }}
          </span>
        </div>
      </div>

      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">{{ appState.t().colIncidentId }}</th>
              <th scope="col">{{ appState.t().colType }}</th>
              <th scope="col">{{ appState.t().colPriority }}</th>
              <th scope="col">{{ appState.t().colStatus }}</th>
              <th scope="col">{{ appState.t().colCoords }}</th>
              <th scope="col">{{ appState.t().colCreated }}</th>
              <th scope="col">{{ appState.t().colActions }}</th>
            </tr>
          </thead>
          <tbody>
            @for (inc of filteredIncidents(); track inc['id']) {
              <tr [class.row-selected]="selectedIncidentId() === '' + inc['id']">
                <td class="mono id-cell">{{ ('' + inc['id']).slice(0, 8) }}…</td>
                <td>
                  <strong>{{ translateEnum(appState.lang(), inc['emergencyType']) }}</strong>
                  @if (inc['triageTag']) {
                    <span class="priority-badge" [ngClass]="priorityClass(inc['triageTag'])">
                      {{ translateEnum(appState.lang(), inc['triageTag']) }}
                    </span>
                  }
                </td>
                <td>
                  <span class="priority-badge" [ngClass]="priorityClass(inc['priority'])">
                    {{ translateEnum(appState.lang(), inc['priority']) }}
                  </span>
                </td>
                <td>
                  <span class="status-pill" [ngClass]="statusClass(inc['status'])">
                    {{ translateEnum(appState.lang(), inc['status']) }}
                  </span>
                </td>
                <td class="mono">{{ formatCoords(inc['location']) }}</td>
                <td class="muted">{{ formatTime(inc['createdAt']) }}</td>
                <td class="action-cell">
                  <button type="button" class="btn-sm btn-outline" (click)="openIncidentDetail('' + inc['id'])">
                    {{ appState.t().btnDetails }}
                  </button>
                  <button type="button" class="btn-sm btn-primary" (click)="inspectSmartEr('' + inc['id'])">
                    {{ appState.t().btnSmartEr }}
                  </button>
                  <button type="button" class="btn-sm btn-outline" (click)="openResponderDispatch('' + inc['id'])">
                    {{ appState.t().btnResponders }}
                  </button>
                  @if (inc['status'] === 'SEARCHING' || inc['status'] === 'RESPONDER_ASSIGNED') {
                    <button type="button" class="btn-sm btn-dark" (click)="dispatchEms('' + inc['id'])">
                      {{ appState.t().btnAssignEms }}
                    </button>
                  }
                </td>
              </tr>
            } @empty {
              <tr><td colspan="7" class="empty-cell">{{ appState.t().noIncidentsMsg }}</td></tr>
            }
          </tbody>
        </table>
      </div>
    </section>

    @if (selectedDetail(); as det) {
      <section class="card-panel smart-er-panel">
        <div class="panel-header">
          <div>
            <h2>{{ appState.t().incidentId }}: <span class="mono">{{ det.incident.id.slice(0, 8) }}…</span></h2>
            <p class="panel-sub">
              {{ translateEnum(appState.lang(), det.incident.emergencyType) }} •
              {{ translateEnum(appState.lang(), det.incident.priority) }} •
              {{ translateEnum(appState.lang(), det.incident.status) }}
              @if (det.notes) {
                • {{ det.notes }}
              }
            </p>
          </div>
          <button type="button" class="btn-sm btn-outline" (click)="selectedDetail.set(null)">{{ appState.t().close }}</button>
        </div>

        <div class="ems-ops-grid">
          <div class="ems-box">
            <h3>Lifecycle &amp; START Triage</h3>
            <div class="inline-row">
              <select [(ngModel)]="nextStatus" aria-label="Next incident status">
                <option value="EMS_ASSIGNED">EMS_ASSIGNED</option>
                <option value="AMBULANCE_ASSIGNED">AMBULANCE_ASSIGNED</option>
                <option value="IN_TRANSIT">IN_TRANSIT</option>
                <option value="HOSPITAL_SELECTED">HOSPITAL_SELECTED</option>
                <option value="AT_HOSPITAL">AT_HOSPITAL</option>
                <option value="RESOLVED">RESOLVED</option>
              </select>
              <button type="button" class="btn-sm btn-primary" (click)="changeIncidentStatus(det.incident.id)">
                {{ appState.t().save }}
              </button>
            </div>
            <div class="inline-row">
              <select [(ngModel)]="triageTagDraft" aria-label="START Triage Tag">
                <option value="RED">RED</option>
                <option value="YELLOW">YELLOW</option>
                <option value="GREEN">GREEN</option>
                <option value="BLACK">BLACK</option>
              </select>
              <button type="button" class="btn-sm btn-outline" (click)="applyTriageTag(det.incident.id)">
                Tag Triage
              </button>
            </div>
          </div>

          <div class="ems-box">
            <h3>Ambulance &amp; Doctor Binding</h3>
            <div class="inline-row">
              <select [(ngModel)]="selectedAmbulanceId" aria-label="Select Ambulance">
                <option value="">-- Ambulance --</option>
                @for (amb of ambulances(); track amb['id']) {
                  <option [value]="amb['id']">{{ amb['callSign'] }} ({{ amb['status'] }})</option>
                }
              </select>
              <button type="button" class="btn-sm btn-primary" [disabled]="!selectedAmbulanceId" (click)="bindAmbulance(det.incident.id)">
                Assign Ambulance
              </button>
            </div>
            <div class="inline-row">
              <select [(ngModel)]="selectedDoctorUserId" aria-label="Select On-Duty Doctor">
                <option value="">-- On-Duty Doctor --</option>
                @for (doc of doctors(); track doc['id']) {
                  @if (doc['ownerUserId']) {
                    <option [value]="doc['ownerUserId']">{{ doc['name'] }} ({{ doc['specialty'] || 'MD' }})</option>
                  }
                }
              </select>
              <button type="button" class="btn-sm btn-outline" [disabled]="!selectedDoctorUserId" (click)="bindDoctor(det.incident.id)">
                Assign Doctor
              </button>
            </div>
          </div>

          <div class="ems-box">
            <h3>EMS → Hospital Medical Handover</h3>
            <div class="handover-form">
              <select [(ngModel)]="handoverHospitalId" aria-label="Receiving Hospital">
                <option value="">-- Receiving Hospital --</option>
                @for (h of hospitals(); track h.id) {
                  <option [value]="h.id">{{ h.name }}</option>
                }
              </select>
              <input type="text" [(ngModel)]="handoverTriageSummary" placeholder="Triage summary (e.g., Stable, GCS 15)" />
              <input type="text" [(ngModel)]="handoverVitals" placeholder="Vitals (BP 120/80, HR 92, SpO2 97%)" />
              <input type="text" [(ngModel)]="handoverInterventions" placeholder="Interventions (O2 4L, IV access)" />
              <button type="button" class="btn-sm btn-primary" [disabled]="!handoverHospitalId" (click)="submitHandover(det.incident.id)">
                Create Handover
              </button>
            </div>
          </div>
        </div>

        @if (det.timeline.length) {
          <div class="timeline-strip">
            @for (ev of det.timeline; track $index) {
              <div class="timeline-chip">
                <strong>{{ translateEnum(appState.lang(), ev.toStatus) }}</strong>
                <span class="muted">{{ formatTime(ev.createdAt) }}</span>
                @if (ev.reason) {
                  <span class="muted">• {{ ev.reason }}</span>
                }
              </div>
            }
          </div>
        }
      </section>
    }

    @if (selectedIncidentId()) {
      <section class="card-panel smart-er-panel">
        <div class="panel-header">
          <div>
            <h2>{{ appState.t().smartErPanelTitle }} {{ selectedIncidentId()?.slice(0, 8) }}…</h2>
            <p class="panel-sub">{{ appState.t().smartErDisclaimer }}</p>
            <div class="formula-chips">
              <span class="formula-chip">30% Travel Time</span>
              <span class="formula-chip">30% Capability</span>
              <span class="formula-chip">25% Specialty</span>
              <span class="formula-chip">15% Congestion</span>
            </div>
          </div>
          <button type="button" class="btn-sm btn-outline" (click)="selectedIncidentId.set(null)">{{ appState.t().close }}</button>
        </div>

        <div class="rec-grid">
          @for (rec of smartErResults(); track rec['hospitalId']; let idx = $index) {
            <div class="rec-card" [class.top-match]="idx === 0">
              <div class="rec-top">
                <div class="rec-name-wrap">
                  <span class="rank-pill" [class.secondary]="idx !== 0">#{{ idx + 1 }}</span>
                  <strong>{{ rec['hospitalName'] }}</strong>
                </div>
                <span class="score-badge">{{ rec['score'] }} / 100</span>
              </div>
              <div class="score-bar-bg" role="progressbar" [attr.aria-valuenow]="asPercent(rec['score'])" aria-valuemin="0" aria-valuemax="100">
                <div class="score-bar-fill" [style.width.%]="asPercent(rec['score'])"></div>
              </div>
              <div class="rec-meta">
                <span>ETA: <strong>{{ rec['etaMinutes'] }} {{ appState.t().minUnit }}</strong></span>
                <button
                  type="button"
                  class="btn-sm btn-primary"
                  (click)="bindHospital(selectedIncidentId()!, '' + rec['hospitalId'], +rec['etaMinutes'])"
                >
                  Select Hospital
                </button>
              </div>
            </div>
          } @empty {
            <div class="empty-cell">No verified hospital matched all mandatory specialty/capability filters.</div>
          }
        </div>
      </section>
    }

    @if (dispatchIncidentId()) {
      <app-responder-dispatch-panel
        [incidentId]="dispatchIncidentId()"
        [incidentSummary]="selectedDispatchIncidentMeta()"
        [detail]="dispatchDetail()"
        [recommendations]="dispatchRecommendations()"
        [responderDirectory]="responderDirectory()"
        [adminVolunteers]="volunteers()"
        [loading]="dispatchLoading()"
        [submitting]="dispatchSubmitting()"
        [errorMessage]="dispatchError()"
        [lang]="appState.lang()"
        (closePanel)="closeResponderDispatch()"
        (refreshDetail)="openResponderDispatch($event)"
        (submitResponders)="submitResponderDispatch($event)"
      />
    }

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>{{ appState.t().fleetTitle }}</h2>
          <p class="panel-sub">{{ appState.t().fleetSub }}</p>
        </div>
        <div class="panel-controls">
          <input type="text" class="search-input" style="min-width:140px" [(ngModel)]="newAmbulanceCallSign" placeholder="Call Sign (MEDIC-09)" />
          <button type="button" class="btn-sm btn-primary" [disabled]="!newAmbulanceCallSign.trim()" (click)="registerAmbulance()">
            Register Ambulance
          </button>
        </div>
      </div>
      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">{{ appState.t().colCallSign }}</th>
              <th scope="col">{{ appState.t().colOpStatus }}</th>
              <th scope="col">{{ appState.t().colLocation }}</th>
              <th scope="col">{{ appState.t().colActions }}</th>
            </tr>
          </thead>
          <tbody>
            @for (amb of ambulances(); track amb['id']) {
              <tr>
                <td><strong>{{ amb['callSign'] }}</strong></td>
                <td>
                  <span class="status-pill" [ngClass]="statusClass(amb['status'])">
                    {{ translateEnum(appState.lang(), amb['status']) }}
                  </span>
                </td>
                <td class="mono">{{ amb['latitude'] ?? '—' }}, {{ amb['longitude'] ?? '—' }}</td>
                <td class="action-cell">
                  <button type="button" class="btn-sm btn-outline" (click)="setAmbulanceStatus('' + amb['id'], 'AVAILABLE')">AVAILABLE</button>
                  <button type="button" class="btn-sm btn-outline" (click)="setAmbulanceStatus('' + amb['id'], 'EN_ROUTE')">EN_ROUTE</button>
                  <button type="button" class="btn-sm btn-outline" (click)="setAmbulanceStatus('' + amb['id'], 'AT_HOSPITAL')">AT_HOSPITAL</button>
                </td>
              </tr>
            } @empty {
              <tr><td colspan="4" class="empty-cell">{{ appState.t().noAmbulancesMsg }}</td></tr>
            }
          </tbody>
        </table>
      </div>
    </section>
  `,
  styles: [
    `
      .ems-ops-grid {
        display: grid;
        grid-template-columns: repeat(auto-fit, minmax(260px, 1fr));
        gap: 14px;
        margin-bottom: 14px;
      }
      .ems-box {
        background: #fff;
        border: 1px solid var(--sa-border);
        border-radius: 12px;
        padding: 14px;
        display: flex;
        flex-direction: column;
        gap: 10px;
      }
      .ems-box h3 {
        margin: 0;
        font-size: 13.5px;
      }
      .inline-row {
        display: flex;
        gap: 8px;
        align-items: center;
        flex-wrap: wrap;
      }
      .inline-row select,
      .handover-form select,
      .handover-form input {
        padding: 8px 10px;
        border: 1px solid #cbd5e1;
        border-radius: 8px;
        font-size: 12.5px;
        flex: 1;
      }
      .handover-form {
        display: flex;
        flex-direction: column;
        gap: 8px;
      }
      .timeline-strip {
        display: flex;
        flex-wrap: wrap;
        gap: 8px;
      }
      .timeline-chip {
        background: #f8fafc;
        border: 1px solid #e2e8f0;
        border-radius: 10px;
        padding: 6px 10px;
        font-size: 12px;
        display: flex;
        gap: 6px;
        align-items: center;
      }
    `,
  ],
})
export class EmsPortalComponent implements OnInit, OnDestroy {
  readonly emsDashboard = signal<Record<string, unknown> | null>(null);
  readonly liveIncidents = signal<Array<Record<string, unknown>>>([]);
  readonly hospitals = signal<HospitalItem[]>([]);
  readonly ambulances = signal<Array<Record<string, unknown>>>([]);
  readonly aeds = signal<Array<Record<string, unknown>>>([]);
  readonly handovers = signal<Array<Record<string, unknown>>>([]);
  readonly doctors = signal<Array<Record<string, unknown>>>([]);
  readonly volunteers = signal<Array<Record<string, unknown>>>([]);
  readonly responderDirectory = signal<MapResponderMarker[]>([]);

  readonly incidentFilter = signal<string>('');
  readonly statusFilter = signal<string>('');
  readonly selectedIncidentId = signal<string | null>(null);
  readonly selectedDetail = signal<EmsIncidentDetail | null>(null);
  readonly smartErResults = signal<Array<Record<string, unknown>>>([]);

  readonly dispatchIncidentId = signal<string | null>(null);
  readonly dispatchDetail = signal<EmsIncidentDetail | null>(null);
  readonly dispatchRecommendations = signal<DispatchRecommendation[]>([]);
  readonly dispatchLoading = signal<boolean>(false);
  readonly dispatchSubmitting = signal<boolean>(false);
  readonly dispatchError = signal<string | null>(null);

  nextStatus = 'EMS_ASSIGNED';
  triageTagDraft = 'RED';
  selectedAmbulanceId = '';
  selectedDoctorUserId = '';
  handoverHospitalId = '';
  handoverTriageSummary = '';
  handoverVitals = '';
  handoverInterventions = '';
  newAmbulanceCallSign = '';

  readonly filteredIncidents = computed(() => {
    const q = this.incidentFilter().trim().toLowerCase();
    const st = this.statusFilter().trim().toUpperCase();
    return this.liveIncidents().filter((inc) => {
      if (st && String(inc['status'] ?? '').toUpperCase() !== st) return false;
      if (!q) return true;
      const text = `${inc['id'] ?? ''} ${inc['emergencyType'] ?? ''} ${inc['priority'] ?? ''} ${inc['status'] ?? ''}`.toLowerCase();
      return text.includes(q);
    });
  });

  readonly selectedDispatchIncidentMeta = computed(() => {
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

  readonly formatCoords = formatCoords;
  readonly formatTime = formatTime;
  readonly priorityClass = priorityClass;
  readonly statusClass = statusClass;
  readonly asPercent = asPercent;
  readonly translateEnum = translateEnum;

  private readonly subs = new Subscription();

  constructor(
    public readonly auth: AuthService,
    public readonly appState: AppStateService,
    private readonly api: EccApiService,
    private readonly route: ActivatedRoute,
    private readonly realtime: RealtimeService,
  ) {}

  ngOnInit(): void {
    this.loadAll();
    const deepIncident = this.route.snapshot.queryParamMap.get('incident');
    if (deepIncident) {
      this.openIncidentDetail(deepIncident);
    }
    this.subs.add(this.realtime.eccIncidentEvents$.subscribe(() => this.loadDashboard()));
    this.subs.add(this.realtime.connected$.subscribe(() => this.loadAll()));
  }

  ngOnDestroy(): void {
    this.subs.unsubscribe();
  }

  @HostListener('document:keydown.escape')
  onEscape(): void {
    if (this.dispatchIncidentId()) {
      this.closeResponderDispatch();
    }
  }

  loadAll(): void {
    this.loadDashboard();
    this.api.getHospitals().subscribe({
      next: (list) => {
        this.hospitals.set(list);
        this.appState.hospitalCount.set(list.length);
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to load hospitals.', this.auth.apiBase),
    });
    this.api.getAmbulances().subscribe({
      next: (list) => this.ambulances.set(list),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load ambulances.', this.auth.apiBase),
    });
    this.api.getAeds().subscribe({
      next: (list) => this.aeds.set(list),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load AED devices.', this.auth.apiBase),
    });
    this.api.getPendingHandovers().subscribe({
      next: (list) => this.handovers.set(list),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load pending handovers.', this.auth.apiBase),
    });
    this.api.getMedicalProviders('DOCTOR').subscribe({
      next: (list) => this.doctors.set(list),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load on-duty doctors.', this.auth.apiBase),
    });
  }

  loadDashboard(): void {
    this.api.getEmsDashboard().subscribe({
      next: (d) => {
        this.emsDashboard.set(d);
        const list = (d['incidents'] as Array<Record<string, unknown>> | undefined) ?? [];
        this.liveIncidents.set(list);
        this.appState.liveIncidentCount.set(list.length);
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to load EMS dashboard.', this.auth.apiBase),
    });
  }

  openIncidentDetail(incidentId: string): void {
    this.api.getEmsIncidentDetail(incidentId).subscribe({
      next: (det) => {
        this.selectedDetail.set(det);
        this.handoverHospitalId = det.incident.assignedHospitalId ?? this.hospitals()[0]?.id ?? '';
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to load incident detail.', this.auth.apiBase),
    });
  }

  changeIncidentStatus(incidentId: string): void {
    this.api.updateIncidentStatus(incidentId, this.nextStatus, 'ECC Operator Status Transition').subscribe({
      next: () => {
        this.appState.showBanner(`Incident updated to ${this.nextStatus}.`, 'success');
        this.loadDashboard();
        this.openIncidentDetail(incidentId);
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to update incident status.', this.auth.apiBase),
    });
  }

  applyTriageTag(incidentId: string): void {
    this.api.updateIncidentTriageTag(incidentId, this.triageTagDraft).subscribe({
      next: () => {
        this.appState.showBanner(`START triage tag set to ${this.triageTagDraft}.`, 'success');
        this.loadDashboard();
        this.openIncidentDetail(incidentId);
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to set START triage tag.', this.auth.apiBase),
    });
  }

  inspectSmartEr(incidentId: string): void {
    this.selectedIncidentId.set(incidentId);
    this.smartErResults.set([]);
    this.api.getSmartErRecommendations(incidentId).subscribe({
      next: (recs) => this.smartErResults.set(recs),
      error: (err) =>
        this.appState.handleHttpError(err, 'Could not load Smart ER recommendations.', this.auth.apiBase),
    });
  }

  bindHospital(incidentId: string, hospitalId: string, etaMinutes?: number): void {
    this.api.selectHospitalForIncident(incidentId, hospitalId, etaMinutes, 'Smart ER ECC selection').subscribe({
      next: (det) => {
        this.selectedDetail.set(det);
        this.appState.showBanner('Receiving hospital selected for incident.', 'success');
        this.loadDashboard();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to bind hospital.', this.auth.apiBase),
    });
  }

  bindAmbulance(incidentId: string): void {
    if (!this.selectedAmbulanceId) return;
    this.api.assignAmbulanceToIncident(incidentId, this.selectedAmbulanceId).subscribe({
      next: (det) => {
        this.selectedDetail.set(det);
        this.appState.showBanner('Ambulance unit assigned.', 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to assign ambulance.', this.auth.apiBase),
    });
  }

  bindDoctor(incidentId: string): void {
    if (!this.selectedDoctorUserId) return;
    this.api.assignDoctorToIncident(incidentId, this.selectedDoctorUserId).subscribe({
      next: (det) => {
        this.selectedDetail.set(det);
        this.appState.showBanner('On-duty physician assigned.', 'success');
        this.loadDashboard();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to assign doctor.', this.auth.apiBase),
    });
  }

  submitHandover(incidentId: string): void {
    if (!this.handoverHospitalId) return;
    this.api
      .createHandover({
        incidentId,
        receivingHospitalId: this.handoverHospitalId,
        triageSummary: this.handoverTriageSummary.trim() || undefined,
        vitalSigns: this.handoverVitals.trim() || undefined,
        interventionsAdministered: this.handoverInterventions.trim() || undefined,
      })
      .subscribe({
        next: () => {
          this.handoverTriageSummary = '';
          this.handoverVitals = '';
          this.handoverInterventions = '';
          this.appState.showBanner('Medical handover transmitted to receiving hospital.', 'success');
          this.loadAll();
        },
        error: (err) => this.appState.handleHttpError(err, 'Failed to create medical handover.', this.auth.apiBase),
      });
  }

  dispatchEms(incidentId: string): void {
    this.api.assignEmsToIncident(incidentId).subscribe({
      next: () => {
        this.appState.showBanner(`EMS coordination started for incident ${incidentId.slice(0, 8)}…`, 'success');
        this.loadDashboard();
      },
      error: (err) =>
        this.appState.handleHttpError(
          err,
          'Incident already assigned or EMS transition not allowed.',
          this.auth.apiBase,
        ),
    });
  }

  openResponderDispatch(incidentId: string): void {
    this.dispatchIncidentId.set(incidentId);
    this.dispatchError.set(null);
    this.dispatchLoading.set(true);
    this.dispatchDetail.set(null);
    this.dispatchRecommendations.set([]);

    this.api.getMapFeed({ ...DEFAULT_MAP_FILTERS, includeResponders: true }).subscribe({
      next: (feed) => this.responderDirectory.set(feed.responders),
      error: (err) => this.appState.handleHttpError(err, 'Failed to fetch responder directory.', this.auth.apiBase),
    });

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
        this.appState.handleHttpError(err, msg, this.auth.apiBase);
      },
    });
  }

  closeResponderDispatch(): void {
    this.dispatchIncidentId.set(null);
    this.dispatchDetail.set(null);
    this.dispatchRecommendations.set([]);
    this.dispatchError.set(null);
  }

  submitResponderDispatch(event: { incidentId: string; responders: ResponderAssignmentItem[] }): void {
    this.dispatchSubmitting.set(true);
    this.dispatchError.set(null);
    this.api.assignEmsResponders(event.incidentId, event.responders).subscribe({
      next: (updatedDetail) => {
        this.dispatchSubmitting.set(false);
        this.dispatchDetail.set(updatedDetail);
        this.appState.showBanner(
          `Assigned ${event.responders.length} responder(s) to incident ${event.incidentId.slice(0, 8)}…`,
          'success',
        );
        this.loadDashboard();
      },
      error: (err) => {
        this.dispatchSubmitting.set(false);
        const msg = parseApiErrorMessage(err, 'Failed to assign selected responders.');
        this.dispatchError.set(msg);
        this.appState.handleHttpError(err, msg, this.auth.apiBase);
      },
    });
  }

  registerAmbulance(): void {
    const callSign = this.newAmbulanceCallSign.trim();
    if (!callSign) return;
    this.api.createAmbulance({ callSign, status: 'AVAILABLE', latitude: 30.0444, longitude: 31.2357 }).subscribe({
      next: () => {
        this.newAmbulanceCallSign = '';
        this.appState.showBanner(`Ambulance ${callSign} registered.`, 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to register ambulance.', this.auth.apiBase),
    });
  }

  setAmbulanceStatus(id: string, status: string): void {
    this.api.updateAmbulanceStatus(id, status).subscribe({
      next: () => {
        this.appState.showBanner(`Ambulance updated to ${status}.`, 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to update ambulance status.', this.auth.apiBase),
    });
  }
}
