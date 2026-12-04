import { Component, OnDestroy, OnInit, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { Subscription } from 'rxjs';
import { AppStateService } from '../../core/app-state.service';
import { AuthService } from '../../core/auth.service';
import { EccApiService } from '../../core/ecc-api.service';
import {
  DoctorCasesResponse,
  MedicalProviderItem,
  ProviderAppointmentItem,
} from '../../core/ecc.models';
import { formatTime, priorityClass, statusClass } from '../../core/format.utils';
import { translateEnum } from '../../core/i18n';
import { RealtimeService } from '../../core/realtime.service';

@Component({
  selector: 'app-doctor-portal',
  standalone: true,
  imports: [CommonModule, FormsModule],
  template: `
    @if (profile(); as doc) {
      <section class="card-panel">
        <div class="panel-header">
          <div>
            <h2>{{ doc.name }}</h2>
            <p class="panel-sub">{{ doc.specialty ?? doc.providerType }} • {{ doc.address }}</p>
          </div>
          <div class="panel-controls">
            <button
              type="button"
              class="btn-sm"
              [ngClass]="doc.onDuty ? 'btn-primary' : 'btn-outline'"
              [attr.aria-pressed]="doc.onDuty"
              (click)="toggleDuty(!doc.onDuty, doc.telemedicineEnabled)"
            >
              On-Duty: {{ doc.onDuty ? appState.t().on : appState.t().off }}
            </button>
            <button
              type="button"
              class="btn-sm"
              [ngClass]="doc.telemedicineEnabled ? 'btn-primary' : 'btn-outline'"
              [attr.aria-pressed]="doc.telemedicineEnabled"
              (click)="toggleDuty(doc.onDuty, !doc.telemedicineEnabled)"
            >
              Telemedicine: {{ doc.telemedicineEnabled ? appState.t().on : appState.t().off }}
            </button>
          </div>
        </div>
      </section>
    }

    @if (casesResp(); as cr) {
      <section class="card-panel">
        <div class="panel-header">
          <div>
            <h2>Assigned Emergency Cases &amp; Handovers</h2>
            <p class="panel-sub">{{ cr.cases.length }} active/assigned case(s)</p>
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
                <th scope="col">{{ appState.t().colTriageSummary }}</th>
                <th scope="col">{{ appState.t().colAction }}</th>
              </tr>
            </thead>
            <tbody>
              @for (c of cr.cases; track c.incidentId) {
                <tr>
                  <td class="mono id-cell">{{ c.incidentId.slice(0, 8) }}…</td>
                  <td>
                    <strong>{{ translateEnum(appState.lang(), c.emergencyType) }}</strong>
                    @if (c.assignedHospitalName) {
                      <div class="muted">{{ c.assignedHospitalName }}</div>
                    }
                  </td>
                  <td><span class="priority-badge" [ngClass]="priorityClass(c.priority)">{{ translateEnum(appState.lang(), c.priority) }}</span></td>
                  <td><span class="status-pill" [ngClass]="statusClass(c.status)">{{ translateEnum(appState.lang(), c.status) }}</span></td>
                  <td>
                    {{ c.triageSummary ?? '—' }}
                    @if (c.allergyAlerts) {
                      <div class="text-red">Allergies: {{ c.allergyAlerts }}</div>
                    }
                  </td>
                  <td>
                    @if (c.handoverId && c.handoverStatus !== 'ACKNOWLEDGED') {
                      <button type="button" class="btn-sm btn-primary" (click)="ackHandover(c.handoverId!)">
                        {{ appState.t().ackReceipt }}
                      </button>
                    }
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
          <h2>Doctor Appointments &amp; Telemedicine Queue</h2>
          <p class="panel-sub">Scoped consultation schedule with full status lifecycle.</p>
        </div>
        <span class="status-pill status-info">{{ appointments().length }} Bookings</span>
      </div>
      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">{{ appState.t().colBookingId }}</th>
              <th scope="col">{{ appState.t().colPatient }}</th>
              <th scope="col">{{ appState.t().colType }}</th>
              <th scope="col">{{ appState.t().colComplaint }}</th>
              <th scope="col">{{ appState.t().colStatus }}</th>
              <th scope="col">{{ appState.t().colAction }}</th>
            </tr>
          </thead>
          <tbody>
            @for (pa of appointments(); track pa.id) {
              <tr>
                <td class="mono id-cell">{{ pa.id.slice(0, 8) }}…</td>
                <td>{{ pa.patientDisplayName ?? 'Patient' }}</td>
                <td><strong>{{ pa.appointmentType }}</strong></td>
                <td>{{ pa.chiefComplaint ?? 'General consultation' }}</td>
                <td>
                  <span class="status-pill" [ngClass]="statusClass(pa.status)">
                    {{ translateEnum(appState.lang(), pa.status) }}
                  </span>
                </td>
                <td class="action-cell">
                  @if (pa.status === 'SCHEDULED') {
                    <button type="button" class="btn-sm btn-primary" (click)="updateStatus(pa.id, 'CONFIRMED')">{{ appState.t().confirm }}</button>
                  }
                  @if (pa.status === 'SCHEDULED' || pa.status === 'CONFIRMED') {
                    <button type="button" class="btn-sm btn-outline" (click)="updateStatus(pa.id, 'COMPLETED')">{{ appState.t().complete }}</button>
                    <button type="button" class="btn-sm btn-outline" (click)="updateStatus(pa.id, 'CANCELLED')">{{ appState.t().cancel }}</button>
                  }
                </td>
              </tr>
            } @empty {
              <tr><td colspan="6" class="empty-cell">{{ appState.t().noData }}</td></tr>
            }
          </tbody>
        </table>
      </div>
    </section>
  `,
})
export class DoctorPortalComponent implements OnInit, OnDestroy {
  readonly profile = signal<MedicalProviderItem | null>(null);
  readonly casesResp = signal<DoctorCasesResponse | null>(null);
  readonly appointments = signal<ProviderAppointmentItem[]>([]);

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
    this.subs.add(this.realtime.portalEvents$.subscribe(() => this.loadAll()));
    this.subs.add(this.realtime.connected$.subscribe(() => this.loadAll()));
  }

  ngOnDestroy(): void {
    this.subs.unsubscribe();
  }

  loadAll(): void {
    if (this.auth.hasAnyRole('DOCTOR')) {
      this.api.getMyDoctorProfile().subscribe({
        next: (p) => {
          this.profile.set(p);
          this.realtime.subscribePortalTopic('doctor', p.id);
        },
        error: (err) => {
          if (err?.status !== 404) {
            this.appState.handleHttpError(err, 'Failed to load doctor profile.', this.auth.apiBase);
          }
        },
      });
      this.api.getMyDoctorCases().subscribe({
        next: (c) => this.casesResp.set(c),
        error: (err) => this.appState.handleHttpError(err, 'Failed to load assigned emergency cases.', this.auth.apiBase),
      });
    }

    this.api.getAllProviderAppointments().subscribe({
      next: (list) => this.appointments.set(list),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load doctor appointments.', this.auth.apiBase),
    });
  }

  toggleDuty(onDuty: boolean, telemedicineEnabled: boolean): void {
    this.api.updateMyDoctorDuty(onDuty, telemedicineEnabled).subscribe({
      next: (p) => {
        this.profile.set(p);
        this.appState.showBanner('Doctor duty / telemedicine status updated.', 'success');
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to update doctor duty.', this.auth.apiBase),
    });
  }

  ackHandover(handoverId: string): void {
    const staff = this.auth.currentUser()?.displayName ?? 'Attending Physician';
    this.api.acknowledgeHandover(handoverId, staff).subscribe({
      next: () => {
        this.appState.showBanner('Handover acknowledged by physician.', 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to acknowledge handover.', this.auth.apiBase),
    });
  }

  updateStatus(appId: string, status: string): void {
    this.api.updateProviderAppointmentStatus(appId, status).subscribe({
      next: () => {
        this.appState.showBanner(`Appointment marked ${status}.`, 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to update appointment status.', this.auth.apiBase),
    });
  }
}
