import { Component, OnDestroy, OnInit, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { Subscription } from 'rxjs';
import { AppStateService } from '../../core/app-state.service';
import { AuthService } from '../../core/auth.service';
import { EccApiService } from '../../core/ecc-api.service';
import { DisasterOverview, DisasterStatus } from '../../core/ecc.models';
import { formatTime, priorityClass, statusClass } from '../../core/format.utils';
import { translateEnum } from '../../core/i18n';
import { RealtimeService } from '../../core/realtime.service';

@Component({
  selector: 'app-disaster-portal',
  standalone: true,
  imports: [CommonModule, FormsModule],
  template: `
    <div class="r5-safety-banner" role="note">
      {{ appState.t().disasterDisclaimer }}
    </div>

    @if (status(); as st) {
      <section class="card-panel">
        <div class="panel-header">
          <div>
            <h2>
              Disaster Mode:
              <span class="status-pill" [ngClass]="st.active ? 'status-critical' : 'status-success'">
                {{ st.active ? 'ACTIVE' : 'STANDBY' }}
              </span>
            </h2>
            <p class="panel-sub">
              @if (st.active) {
                {{ st.disasterType }} ({{ st.disasterLevel }}) • {{ st.affectedArea }} • {{ st.activeIncidentsCount }} active / {{ st.respondersMobilizedCount }} responders
              } @else {
                Normal emergency coordination mode.
              }
            </p>
          </div>
          @if (auth.hasAnyRole('EMS', 'ADMIN') && st.active) {
            <button type="button" class="btn-sm btn-dark" (click)="deactivate()">Deactivate Disaster Mode</button>
          }
        </div>

        @if (auth.hasAnyRole('EMS', 'ADMIN') && !st.active) {
          <div class="disaster-form">
            <select [(ngModel)]="disasterType" aria-label="Disaster Type">
              <option value="MASS_CASUALTY">MASS_CASUALTY</option>
              <option value="BUILDING_COLLAPSE">BUILDING_COLLAPSE</option>
              <option value="EARTHQUAKE">EARTHQUAKE</option>
              <option value="INDUSTRIAL_HAZMAT">INDUSTRIAL_HAZMAT</option>
            </select>
            <select [(ngModel)]="disasterLevel" aria-label="Disaster Level">
              <option value="LEVEL_1">LEVEL_1</option>
              <option value="LEVEL_2">LEVEL_2</option>
              <option value="LEVEL_3">LEVEL_3</option>
            </select>
            <input type="text" [(ngModel)]="affectedArea" placeholder="Affected area (e.g., Downtown Cairo)" />
            <button type="button" class="btn-sm btn-primary" [disabled]="!affectedArea.trim()" (click)="activate()">
              Activate Disaster Mode
            </button>
          </div>
        }
      </section>
    }

    @if (overview(); as ov) {
      <section class="kpi-grid">
        <div class="kpi-card accent-red">
          <div class="kpi-head"><div class="kpi-title">{{ translateEnum(appState.lang(), 'RED') }}</div></div>
          <div class="kpi-num">{{ ov.redCount }}</div>
        </div>
        <div class="kpi-card accent-amber">
          <div class="kpi-head"><div class="kpi-title">{{ translateEnum(appState.lang(), 'YELLOW') }}</div></div>
          <div class="kpi-num">{{ ov.yellowCount }}</div>
        </div>
        <div class="kpi-card accent-teal">
          <div class="kpi-head"><div class="kpi-title">{{ translateEnum(appState.lang(), 'GREEN') }}</div></div>
          <div class="kpi-num">{{ ov.greenCount }}</div>
        </div>
        <div class="kpi-card">
          <div class="kpi-head"><div class="kpi-title">{{ translateEnum(appState.lang(), 'BLACK') }}</div></div>
          <div class="kpi-num">{{ ov.blackCount }}</div>
        </div>
      </section>

      <section class="card-panel">
        <div class="panel-header">
          <div>
            <h2>START Mass-Casualty Priority Queue</h2>
            <p class="panel-sub">Update field triage tags (RED / YELLOW / GREEN / BLACK).</p>
          </div>
        </div>
        <div class="table-wrap">
          <table class="ecc-table">
            <thead>
              <tr>
                <th scope="col">{{ appState.t().colIncidentId }}</th>
                <th scope="col">{{ appState.t().colType }}</th>
                <th scope="col">START Tag</th>
                <th scope="col">{{ appState.t().colStatus }}</th>
                <th scope="col">{{ appState.t().colAction }}</th>
              </tr>
            </thead>
            <tbody>
              @for (inc of ov.priorityQueue; track inc.id) {
                <tr>
                  <td class="mono id-cell">{{ inc.id.slice(0, 8) }}…</td>
                  <td><strong>{{ translateEnum(appState.lang(), inc.emergencyType) }}</strong></td>
                  <td>
                    <span class="priority-badge" [ngClass]="priorityClass(inc.triageTag ?? inc.priority)">
                      {{ translateEnum(appState.lang(), inc.triageTag ?? 'RED') }}
                    </span>
                  </td>
                  <td><span class="status-pill" [ngClass]="statusClass(inc.status)">{{ translateEnum(appState.lang(), inc.status) }}</span></td>
                  <td class="action-cell">
                    @for (tag of ['RED', 'YELLOW', 'GREEN', 'BLACK']; track tag) {
                      <button type="button" class="btn-sm btn-outline" (click)="setTag(inc.id, tag)">{{ tag }}</button>
                    }
                  </td>
                </tr>
              } @empty {
                <tr><td colspan="5" class="empty-cell">{{ appState.t().noData }}</td></tr>
              }
            </tbody>
          </table>
        </div>
      </section>
    }
  `,
  styles: [
    `
      .disaster-form {
        display: flex;
        flex-wrap: wrap;
        gap: 8px;
        align-items: center;
      }
      .disaster-form select,
      .disaster-form input {
        padding: 8px 10px;
        border: 1px solid #cbd5e1;
        border-radius: 8px;
      }
    `,
  ],
})
export class DisasterPortalComponent implements OnInit, OnDestroy {
  readonly status = signal<DisasterStatus | null>(null);
  readonly overview = signal<DisasterOverview | null>(null);

  disasterType = 'MASS_CASUALTY';
  disasterLevel = 'LEVEL_2';
  affectedArea = 'Downtown Cairo Sector';

  readonly formatTime = formatTime;
  readonly priorityClass = priorityClass;
  readonly statusClass = statusClass;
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
    this.subs.add(this.realtime.disasterEvents$.subscribe(() => this.loadAll()));
  }

  ngOnDestroy(): void {
    this.subs.unsubscribe();
  }

  loadAll(): void {
    this.api.getDisasterStatus().subscribe({
      next: (st) => {
        this.status.set(st);
        this.appState.disasterActive.set(st.active);
        this.appState.disasterStatus.set(st);
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to load disaster status.', this.auth.apiBase),
    });

    if (this.auth.hasAnyRole('EMS', 'ADMIN', 'VOLUNTEER')) {
      this.api.getDisasterOverview().subscribe({
        next: (ov) => this.overview.set(ov),
        error: (err) => this.appState.handleHttpError(err, 'Failed to load disaster overview.', this.auth.apiBase),
      });
    }
  }

  activate(): void {
    this.api
      .activateDisaster({
        disasterType: this.disasterType,
        disasterLevel: this.disasterLevel,
        affectedArea: this.affectedArea.trim(),
        centerLat: 30.0444,
        centerLng: 31.2357,
        radiusKm: 5,
      })
      .subscribe({
        next: () => {
          this.appState.showBanner('Disaster Mode activated.', 'info');
          this.loadAll();
        },
        error: (err) => this.appState.handleHttpError(err, 'Failed to activate disaster mode.', this.auth.apiBase),
      });
  }

  deactivate(): void {
    this.api.deactivateDisaster().subscribe({
      next: () => {
        this.appState.showBanner('Disaster Mode deactivated.', 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to deactivate disaster mode.', this.auth.apiBase),
    });
  }

  setTag(incidentId: string, tag: string): void {
    this.api.updateIncidentTriageTag(incidentId, tag).subscribe({
      next: () => {
        this.appState.showBanner(`START triage tag updated to ${tag}.`, 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to update START triage tag.', this.auth.apiBase),
    });
  }
}
