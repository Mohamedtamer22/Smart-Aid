import { Component, OnInit, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { AppStateService } from '../../core/app-state.service';
import { AuthService } from '../../core/auth.service';
import { EccApiService } from '../../core/ecc-api.service';
import { AnalyticsOverview, ResearchReport, SandboxAdapterStatus } from '../../core/ecc.models';
import { asPercent } from '../../core/format.utils';

@Component({
  selector: 'app-analytics-page',
  standalone: true,
  imports: [CommonModule],
  template: `
    @if (analytics(); as ov) {
      <div class="analytics-meta-strip">
        <span class="sandbox-badge">
          {{ ov.demoBaseline ? appState.t().demoBaseline : appState.t().dbComputed }} • {{ ov.dataSource }}
        </span>
        <span class="status-pill status-info">
          {{ appState.t().avgResponse }} <strong>{{ ov.averageResponseTimeMinutes }} {{ appState.t().minUnit }}</strong>
        </span>
        <span class="status-pill status-success">
          {{ appState.t().volAcceptance }} <strong>{{ ov.volunteerAcceptanceRatePercent }}%</strong>
        </span>
      </div>
      @if (ov.disclaimer) {
        <div class="r5-safety-banner" role="note">{{ appState.lang() === 'ar' ? appState.r5Disclaimer() : ov.disclaimer }}</div>
      }
    }

    <section class="kpi-grid">
      <div class="kpi-card accent-teal">
        <div class="kpi-head">
          <div class="kpi-title">{{ appState.t().smartErMeanScore }}</div>
          <div class="kpi-icon teal">★</div>
        </div>
        <div class="kpi-num">{{ researchReport()?.smartErAverageScore ?? '—' }}</div>
        <div class="kpi-meta">{{ appState.t().kpiSmartErReady }}</div>
      </div>
      <div class="kpi-card accent-amber">
        <div class="kpi-head">
          <div class="kpi-title">{{ appState.t().nearestBaseline }}</div>
          <div class="kpi-icon amber">◎</div>
        </div>
        <div class="kpi-num">{{ researchReport()?.nearestAverageScore ?? '—' }}</div>
        <div class="kpi-meta">Proximity Only</div>
      </div>
      <div class="kpi-card accent-red">
        <div class="kpi-head">
          <div class="kpi-title">{{ appState.t().randomBaseline }}</div>
          <div class="kpi-icon red">↺</div>
        </div>
        <div class="kpi-num">{{ researchReport()?.randomAverageScore ?? '—' }}</div>
        <div class="kpi-meta">Fixed Seed (42) Reproducible</div>
      </div>
      <div class="kpi-card accent-blue">
        <div class="kpi-head">
          <div class="kpi-title">{{ appState.t().totalIncidents }}</div>
          <div class="kpi-icon blue">#</div>
        </div>
        <div class="kpi-num">{{ analytics()?.totalIncidents ?? '—' }}</div>
        <div class="kpi-meta">{{ appState.t().resolvedLabel }} <strong>{{ analytics()?.resolvedIncidents ?? 0 }}</strong></div>
      </div>
    </section>

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>{{ appState.t().strategyCompTitle }}</h2>
          <p class="panel-sub">{{ researchReport()?.summaryNotes ?? appState.t().strategyReqMsg }}</p>
        </div>
        <div class="panel-controls">
          @if (researchReport(); as rr) {
            <span class="sandbox-badge">
              {{ rr.demoBaseline ? appState.t().demoBaseline : 'LIVE' }} • {{ rr.dataSource }}
            </span>
          }
          <span class="status-pill status-success">Reproducible Seed (42)</span>
        </div>
      </div>

      @if (researchReport(); as rr) {
        @if (rr.disclaimer) {
          <div class="r5-safety-banner" role="note">{{ appState.lang() === 'ar' ? appState.r5Disclaimer() : rr.disclaimer }}</div>
        }
        <div class="benchmark-bars">
          <div class="bench-row">
            <div class="bench-label-row">
              <span><strong>Smart ER Multi-Factor Routing</strong></span>
              <span class="bench-score teal">{{ rr.smartErAverageScore }} / 100</span>
            </div>
            <div class="score-bar-bg tall" role="progressbar" [attr.aria-valuenow]="asPercent(rr.smartErAverageScore)" aria-valuemin="0" aria-valuemax="100">
              <div class="score-bar-fill teal" [style.width.%]="asPercent(rr.smartErAverageScore)"></div>
            </div>
          </div>

          <div class="bench-row">
            <div class="bench-label-row">
              <span><strong>Nearest-Hospital Baseline</strong></span>
              <span class="bench-score amber">{{ rr.nearestAverageScore }} / 100</span>
            </div>
            <div class="score-bar-bg tall" role="progressbar" [attr.aria-valuenow]="asPercent(rr.nearestAverageScore)" aria-valuemin="0" aria-valuemax="100">
              <div class="score-bar-fill amber" [style.width.%]="asPercent(rr.nearestAverageScore)"></div>
            </div>
          </div>

          <div class="bench-row">
            <div class="bench-label-row">
              <span><strong>Seeded Random Baseline</strong></span>
              <span class="bench-score red">{{ rr.randomAverageScore }} / 100</span>
            </div>
            <div class="score-bar-bg tall" role="progressbar" [attr.aria-valuenow]="asPercent(rr.randomAverageScore)" aria-valuemin="0" aria-valuemax="100">
              <div class="score-bar-fill red" [style.width.%]="asPercent(rr.randomAverageScore)"></div>
            </div>
          </div>
        </div>
      } @else if (!auth.hasAnyRole('EMS', 'ADMIN')) {
        <div class="banner-info" role="status">{{ appState.t().roleScopedNotice }}</div>
      }
    </section>

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>{{ appState.t().sandboxSectionTitle }}</h2>
          <p class="panel-sub">{{ appState.t().sandboxSectionSub }}</p>
        </div>
        <span class="sandbox-badge">{{ (sandboxAdapters().length ? sandboxAdapters() : (analytics()?.adapters ?? [])).length }} {{ appState.t().adaptersLabel }}</span>
      </div>

      <div class="adapter-grid">
        @for (ad of (sandboxAdapters().length ? sandboxAdapters() : (analytics()?.adapters ?? [])); track ad.adapterKey) {
          <article class="adapter-card">
            <div class="adapter-head">
              <strong>{{ ad.adapterName }}</strong>
              <span class="sandbox-badge">{{ ad.badge }}</span>
            </div>
            <div class="muted mono">{{ ad.adapterKey }} • mode={{ ad.mode }}</div>
            <p class="adapter-disclaimer">{{ ad.disclaimer }}</p>
          </article>
        } @empty {
          <div class="empty-cell">{{ appState.t().noAdaptersMsg }}</div>
        }
      </div>
    </section>
  `,
})
export class AnalyticsPageComponent implements OnInit {
  readonly analytics = signal<AnalyticsOverview | null>(null);
  readonly researchReport = signal<ResearchReport | null>(null);
  readonly sandboxAdapters = signal<SandboxAdapterStatus[]>([]);

  readonly asPercent = asPercent;

  constructor(
    public readonly auth: AuthService,
    public readonly appState: AppStateService,
    private readonly api: EccApiService,
  ) {}

  ngOnInit(): void {
    this.api.getAnalyticsDashboard().subscribe({
      next: (d) => this.analytics.set(d),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load analytics dashboard.', this.auth.apiBase),
    });
    this.api.getSandboxStatus().subscribe({
      next: (adapters) => this.sandboxAdapters.set(adapters),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load sandbox adapter status.', this.auth.apiBase),
    });
    if (this.auth.hasAnyRole('EMS', 'ADMIN')) {
      this.api.getSmartErResearchComparison().subscribe({
        next: (r) => this.researchReport.set(r),
        error: (err) => this.appState.handleHttpError(err, 'Failed to load Smart ER comparison.', this.auth.apiBase),
      });
    }
  }
}
