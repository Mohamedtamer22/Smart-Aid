import { Component, OnDestroy, OnInit, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { Subscription } from 'rxjs';
import { AppStateService } from '../../core/app-state.service';
import { AuthService } from '../../core/auth.service';
import { EccApiService } from '../../core/ecc-api.service';
import {
  HospitalCaseItem,
  HospitalItem,
  HospitalPartnerStatus,
  MedicalHandoverItem,
} from '../../core/ecc.models';
import {
  asPercent,
  congestionClass,
  formatTime,
  priorityClass,
  statusClass,
} from '../../core/format.utils';
import { translateEnum } from '../../core/i18n';
import { RealtimeService } from '../../core/realtime.service';

@Component({
  selector: 'app-hospital-portal',
  standalone: true,
  imports: [CommonModule, FormsModule],
  template: `
    @if (partnerStatus(); as ps) {
      <section class="card-panel">
        <div class="panel-header">
          <div>
            <h2>{{ ps.organizationName }}</h2>
            <p class="panel-sub">Reg #{{ ps.registrationNumber }} • Submitted {{ formatTime(ps.submittedAt) }}</p>
          </div>
          <span class="status-pill" [ngClass]="statusClass(ps.status)">
            {{ translateEnum(appState.lang(), ps.status) }}
          </span>
        </div>
      </section>
    }

    @if (auth.hasAnyRole('HOSPITAL')) {
      <section class="card-panel">
        <div class="panel-header">
          <div>
            <h2>Incoming En-Route Cases &amp; ER Acknowledgements</h2>
            <p class="panel-sub">{{ ownHospitalName() || 'Verified Hospital Queue' }}</p>
          </div>
          <span class="status-pill status-info">{{ incomingCases().length }} Cases</span>
        </div>
        <div class="table-wrap">
          <table class="ecc-table">
            <thead>
              <tr>
                <th scope="col">{{ appState.t().colIncidentId }}</th>
                <th scope="col">{{ appState.t().colType }}</th>
                <th scope="col">{{ appState.t().colPriority }}</th>
                <th scope="col">{{ appState.t().colStatus }}</th>
                <th scope="col">{{ appState.t().colEtaCol }}</th>
                <th scope="col">{{ appState.t().colAction }}</th>
              </tr>
            </thead>
            <tbody>
              @for (c of incomingCases(); track c.incidentId) {
                <tr>
                  <td class="mono id-cell">{{ c.incidentId.slice(0, 8) }}…</td>
                  <td>
                    <strong>{{ translateEnum(appState.lang(), c.emergencyType) }}</strong>
                    @if (c.ambulanceCallSign) {
                      <div class="muted">Ambulance: {{ c.ambulanceCallSign }}</div>
                    }
                  </td>
                  <td><span class="priority-badge" [ngClass]="priorityClass(c.priority)">{{ translateEnum(appState.lang(), c.priority) }}</span></td>
                  <td><span class="status-pill" [ngClass]="statusClass(c.status)">{{ translateEnum(appState.lang(), c.status) }}</span></td>
                  <td>{{ c.etaToHospitalMinutes ?? '—' }} {{ appState.t().minUnit }}</td>
                  <td class="action-cell">
                    <button type="button" class="btn-sm btn-primary" (click)="acknowledgeIncoming(c.incidentId, true)">Accept</button>
                    <button type="button" class="btn-sm btn-outline" (click)="acknowledgeIncoming(c.incidentId, false)">Flag Diversion</button>
                  </td>
                </tr>
              } @empty {
                <tr><td colspan="6" class="empty-cell">{{ appState.t().noData }}</td></tr>
              }
            </tbody>
          </table>
        </div>
      </section>
    }

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>{{ appState.t().hospTitle }}</h2>
          <p class="panel-sub">{{ appState.t().hospSub }}</p>
        </div>
        <span class="status-pill status-info">{{ visibleHospitals().length }} Hospitals</span>
      </div>
      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">{{ appState.t().colHospital }}</th>
              <th scope="col">ER / ICU Beds</th>
              <th scope="col">{{ appState.t().colCongestionPresets }}</th>
              <th scope="col">{{ appState.t().colAction }}</th>
            </tr>
          </thead>
          <tbody>
            @for (h of visibleHospitals(); track h.id) {
              <tr>
                <td>
                  <div class="role-pill-row">
                    <strong>{{ h.name }}</strong>
                    <span class="status-pill" [ngClass]="h.verified ? 'status-success' : 'status-warning'">
                      {{ h.verified ? appState.t().verified : appState.t().unverified }}
                    </span>
                    @if (h.sandboxData) {
                      <span class="sandbox-badge">{{ appState.t().demoSandbox }}</span>
                    }
                  </div>
                  <div class="muted mono">
                    {{ h.latitude }}, {{ h.longitude }} • {{ appState.t().liveCongestionLabel }} {{ h.estimatedCongestion ?? '—' }}%
                  </div>
                  @if (h.specialties.length || h.resources.length) {
                    <div class="meta-chip-row">
                      @for (spec of h.specialties; track spec) {
                        <span class="meta-chip">{{ spec }}</span>
                      }
                      @for (res of h.resources; track res) {
                        <span class="meta-chip resource">{{ res }}</span>
                      }
                    </div>
                  }
                </td>
                <td>
                  <div class="bed-inputs">
                    <label>ER <input type="number" min="0" class="num-input" [(ngModel)]="erBedsDraft[h.id]" /></label>
                    <label>ICU <input type="number" min="0" class="num-input" [(ngModel)]="icuBedsDraft[h.id]" /></label>
                  </div>
                </td>
                <td>
                  <div class="congestion-control">
                    <div class="mini-bar-track" role="progressbar" [attr.aria-valuenow]="asPercent(selectedCongestion[h.id])" aria-valuemin="0" aria-valuemax="100">
                      <div class="mini-bar-fill" [ngClass]="congestionClass(selectedCongestion[h.id])" [style.width.%]="asPercent(selectedCongestion[h.id])"></div>
                    </div>
                    <div class="preset-row">
                      <input type="number" min="0" max="100" class="num-input" [attr.aria-label]="'Congestion percentage for ' + h.name" [ngModel]="selectedCongestion[h.id]" (ngModelChange)="onCongestionInput(h.id, $event)" />
                      <button type="button" class="preset-btn" [class.active]="selectedCongestion[h.id] === 25" (click)="setCongestionPreset(h.id, 25)">25%</button>
                      <button type="button" class="preset-btn" [class.active]="selectedCongestion[h.id] === 50" (click)="setCongestionPreset(h.id, 50)">50%</button>
                      <button type="button" class="preset-btn" [class.active]="selectedCongestion[h.id] === 80" (click)="setCongestionPreset(h.id, 80)">80%</button>
                      @if (dirtyCongestionIds.has(h.id)) {
                        <span class="dirty-pill">{{ appState.t().edited }}</span>
                      }
                    </div>
                  </div>
                </td>
                <td class="action-cell">
                  <button type="button" class="btn-sm btn-primary" (click)="updateCapacity(h.id)">{{ appState.t().saveCapacity }}</button>
                  <button type="button" class="btn-sm btn-outline" (click)="saveCapabilities(h.id)">Save Beds</button>
                  @if (dirtyCongestionIds.has(h.id)) {
                    <button type="button" class="btn-sm btn-outline" (click)="resetCongestionDraft(h.id)">{{ appState.t().reset }}</button>
                  }
                </td>
              </tr>
            } @empty {
              <tr><td colspan="4" class="empty-cell">{{ appState.t().noHospitalsMsg }}</td></tr>
            }
          </tbody>
        </table>
      </div>
    </section>

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>{{ appState.t().handoverTitle }}</h2>
          <p class="panel-sub">{{ appState.t().handoverSub }}</p>
        </div>
        <span class="status-pill status-warning">{{ handovers().length }} {{ appState.t().pendingLabel }}</span>
      </div>
      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">{{ appState.t().colIncident }}</th>
              <th scope="col">{{ appState.t().colTriageSummary }}</th>
              <th scope="col">{{ appState.t().colVitalSigns }}</th>
              <th scope="col">{{ appState.t().colInterventions }}</th>
              <th scope="col">{{ appState.t().colAction }}</th>
            </tr>
          </thead>
          <tbody>
            @for (ho of handovers(); track ho.id) {
              <tr>
                <td class="mono id-cell">{{ ho.incidentId.slice(0, 8) }}…</td>
                <td><strong>{{ ho.triageSummary ?? '—' }}</strong></td>
                <td>{{ ho.vitalSigns ?? '—' }}</td>
                <td>{{ ho.interventionsAdministered ?? '—' }}</td>
                <td>
                  <button type="button" class="btn-sm btn-primary" (click)="acknowledgeHandover(ho.id)">
                    {{ appState.t().ackReceipt }}
                  </button>
                </td>
              </tr>
            } @empty {
              <tr><td colspan="5" class="empty-cell">{{ appState.t().noHandoversMsg }}</td></tr>
            }
          </tbody>
        </table>
      </div>
    </section>
  `,
  styles: [
    `
      .bed-inputs {
        display: flex;
        flex-direction: column;
        gap: 6px;
        font-size: 12px;
        font-weight: 700;
      }
      .bed-inputs label {
        display: flex;
        align-items: center;
        gap: 6px;
      }
    `,
  ],
})
export class HospitalPortalComponent implements OnInit, OnDestroy {
  readonly partnerStatus = signal<HospitalPartnerStatus | null>(null);
  readonly hospitals = signal<HospitalItem[]>([]);
  readonly incomingCases = signal<HospitalCaseItem[]>([]);
  readonly ownHospitalName = signal<string>('');
  readonly ownHospitalId = signal<string | null>(null);
  readonly handovers = signal<MedicalHandoverItem[]>([]);

  selectedCongestion: Record<string, number> = {};
  erBedsDraft: Record<string, number> = {};
  icuBedsDraft: Record<string, number> = {};
  readonly dirtyCongestionIds = new Set<string>();

  readonly formatTime = formatTime;
  readonly priorityClass = priorityClass;
  readonly statusClass = statusClass;
  readonly congestionClass = congestionClass;
  readonly asPercent = asPercent;
  readonly translateEnum = translateEnum;

  private readonly subs = new Subscription();

  constructor(
    public readonly auth: AuthService,
    public readonly appState: AppStateService,
    private readonly api: EccApiService,
    private readonly realtime: RealtimeService,
  ) {}

  ngOnInit(): void {
    this.loadAll();
    this.subs.add(this.realtime.portalEvents$.subscribe(() => this.loadAll()));
    this.subs.add(this.realtime.connected$.subscribe(() => this.loadAll()));
  }

  ngOnDestroy(): void {
    this.subs.unsubscribe();
  }

  visibleHospitals(): HospitalItem[] {
    const ownId = this.ownHospitalId();
    if (ownId && !this.auth.hasAnyRole('ADMIN', 'EMS')) {
      const filtered = this.hospitals().filter((h) => h.id === ownId);
      if (filtered.length) return filtered;
    }
    return this.hospitals();
  }

  loadAll(): void {
    if (this.auth.hasAnyRole('HOSPITAL')) {
      this.api.getHospitalPartnerStatus().subscribe({
        next: (ps) => {
          this.partnerStatus.set(ps);
          if (ps.hospitalId) {
            this.ownHospitalId.set(ps.hospitalId);
            this.realtime.subscribePortalTopic('hospital', ps.hospitalId);
          }
        },
        error: (err) => {
          if (err?.status !== 404) {
            this.appState.handleHttpError(err, 'Failed to load hospital partner status.', this.auth.apiBase);
          }
        },
      });

      this.api.getMyHospitalCases().subscribe({
        next: (res) => {
          this.ownHospitalId.set(res.hospitalId);
          this.ownHospitalName.set(res.hospitalName);
          this.incomingCases.set(res.cases);
          this.realtime.subscribePortalTopic('hospital', res.hospitalId);
        },
        error: (err) => {
          if (err?.status !== 403 && err?.status !== 404) {
            this.appState.handleHttpError(err, 'Failed to load incoming hospital cases.', this.auth.apiBase);
          }
        },
      });
    }

    this.api.getHospitals().subscribe({
      next: (list) => {
        this.hospitals.set(list);
        this.appState.hospitalCount.set(list.length);
        for (const h of list) {
          if (!h.id) continue;
          if (!this.dirtyCongestionIds.has(h.id)) {
            this.selectedCongestion[h.id] = h.estimatedCongestion ?? 35;
          }
          if (this.erBedsDraft[h.id] === undefined) {
            this.erBedsDraft[h.id] = h.erBedsAvailable ?? 6;
          }
          if (this.icuBedsDraft[h.id] === undefined) {
            this.icuBedsDraft[h.id] = h.icuBedsAvailable ?? 2;
          }
        }
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to load hospitals.', this.auth.apiBase),
    });

    this.api.getPendingHandovers().subscribe({
      next: (list) => this.handovers.set(list as MedicalHandoverItem[]),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load handovers.', this.auth.apiBase),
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
    this.api
      .updateHospitalCapacity(
        hospitalId,
        val,
        'ECC Web Portal Update',
        this.erBedsDraft[hospitalId],
        this.icuBedsDraft[hospitalId],
      )
      .subscribe({
        next: () => {
          this.dirtyCongestionIds.delete(hospitalId);
          this.appState.showBanner(`Hospital capacity updated to ${val}% congestion.`, 'success');
          this.loadAll();
        },
        error: (err) =>
          this.appState.handleHttpError(
            err,
            'Permission denied or failed to update hospital capacity.',
            this.auth.apiBase,
          ),
      });
  }

  saveCapabilities(hospitalId: string): void {
    this.api
      .updateHospitalCapabilities(hospitalId, {
        erBedsAvailable: this.erBedsDraft[hospitalId],
        icuBedsAvailable: this.icuBedsDraft[hospitalId],
      })
      .subscribe({
        next: () => {
          this.appState.showBanner('Hospital ER/ICU bed availability saved.', 'success');
          this.loadAll();
        },
        error: (err) => this.appState.handleHttpError(err, 'Failed to update capabilities.', this.auth.apiBase),
      });
  }

  acknowledgeIncoming(incidentId: string, accepted: boolean): void {
    this.api.acknowledgeHospitalCase(incidentId, accepted).subscribe({
      next: () => {
        this.appState.showBanner(
          accepted ? 'Incoming case accepted by ER.' : 'Incoming case flagged for diversion.',
          'success',
        );
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to acknowledge case.', this.auth.apiBase),
    });
  }

  acknowledgeHandover(handoverId: string): void {
    const staff = this.auth.currentUser()?.displayName ?? 'Hospital ER Lead';
    this.api.acknowledgeHandover(handoverId, staff).subscribe({
      next: () => {
        this.appState.showBanner(`Medical handover acknowledged by ${staff}.`, 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Unable to acknowledge handover.', this.auth.apiBase),
    });
  }
}
