import { Component, OnDestroy, OnInit, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { Subscription } from 'rxjs';
import { AppStateService } from '../../core/app-state.service';
import { AuthService } from '../../core/auth.service';
import { EccApiService } from '../../core/ecc-api.service';
import { LabAppointmentItem, LabServiceItem, LaboratoryItem } from '../../core/ecc.models';
import { formatTime, statusClass, triggerBlobDownload } from '../../core/format.utils';
import { translateEnum } from '../../core/i18n';
import { RealtimeService } from '../../core/realtime.service';

@Component({
  selector: 'app-laboratory-portal',
  standalone: true,
  imports: [CommonModule, FormsModule],
  template: `
    <div class="r5-safety-banner" role="note">
      {{ appState.t().labSafetyDisclaimer }}
    </div>

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>{{ activeLab()?.name ?? 'Smart Laboratory Portal' }}</h2>
          <p class="panel-sub">{{ activeLab()?.address ?? '' }}</p>
        </div>
        @if (laboratories().length > 1) {
          <select [ngModel]="selectedLabId()" (ngModelChange)="selectLab($event)" aria-label="Select Laboratory">
            @for (lab of laboratories(); track lab.id) {
              <option [value]="lab.id">{{ lab.name }}</option>
            }
          </select>
        }
      </div>

      <h3>Lab Test Catalog</h3>
      <div class="lab-create-row">
        <input type="text" [(ngModel)]="newSvcName" placeholder="Test name (e.g., Troponin-I)" />
        <input type="text" [(ngModel)]="newSvcCategory" placeholder="Category (CARDIAC)" />
        <input type="text" [(ngModel)]="newSvcPrep" placeholder="Preparation instructions" />
        <input type="number" min="1" class="num-input" [(ngModel)]="newSvcHours" placeholder="Hrs" />
        <input type="number" min="0" class="num-input" [(ngModel)]="newSvcPrice" placeholder="Price" />
        <label class="inline-check"><input type="checkbox" [(ngModel)]="newSvcHome" /> Home Collection</label>
        <button type="button" class="btn-sm btn-primary" [disabled]="!newSvcName.trim()" (click)="createService()">Add Test</button>
      </div>

      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">{{ appState.t().colName }}</th>
              <th scope="col">Category &amp; Sample</th>
              <th scope="col">Prep Instructions</th>
              <th scope="col">Home Collection</th>
              <th scope="col">Available</th>
              <th scope="col">{{ appState.t().colAction }}</th>
            </tr>
          </thead>
          <tbody>
            @for (svc of services(); track svc.id) {
              <tr>
                <td><strong>{{ svc.serviceName }}</strong> ({{ svc.turnaroundHours ?? '—' }}h)</td>
                <td>{{ svc.category ?? '—' }} • {{ svc.sampleType ?? 'Blood' }}</td>
                <td>{{ svc.preparationInstructions ?? 'None' }}</td>
                <td>{{ svc.homeCollectionSupported ? appState.t().verifiedYes : appState.t().verifiedNo }}</td>
                <td>{{ svc.available ? appState.t().on : appState.t().off }}</td>
                <td class="action-cell">
                  <button type="button" class="btn-sm btn-outline" (click)="toggleServiceFlag(svc, 'available')">
                    {{ svc.available ? 'Pause' : 'Enable' }}
                  </button>
                  <button type="button" class="btn-sm btn-outline" (click)="toggleServiceFlag(svc, 'homeCollectionSupported')">
                    Toggle Home
                  </button>
                </td>
              </tr>
            } @empty {
              <tr><td colspan="6" class="empty-cell">{{ appState.t().noData }}</td></tr>
            }
          </tbody>
        </table>
      </div>
    </section>

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>Laboratory Appointments Queue</h2>
          <p class="panel-sub">Progress sample status and publish structured / PDF laboratory reports.</p>
        </div>
        <span class="status-pill status-info">{{ appointments().length }} Bookings</span>
      </div>
      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">{{ appState.t().colAppointmentId }}</th>
              <th scope="col">{{ appState.t().colPatient }}</th>
              <th scope="col">{{ appState.t().colScheduled }}</th>
              <th scope="col">{{ appState.t().colStatus }}</th>
              <th scope="col">{{ appState.t().colResultSummary }}</th>
              <th scope="col">{{ appState.t().colActions }}</th>
            </tr>
          </thead>
          <tbody>
            @for (app of appointments(); track app.id) {
              <tr>
                <td class="mono id-cell">
                  {{ app.serviceName ?? app.id.slice(0, 8) }}
                  @if (app.homeCollection) {
                    <div class="muted">Home: {{ app.collectionAddress }}</div>
                  }
                </td>
                <td>{{ app.patientDisplayName ?? 'Patient' }}</td>
                <td class="muted">{{ formatTime(app.scheduledAt) }}</td>
                <td>
                  <span class="status-pill" [ngClass]="statusClass(app.status)">
                    {{ translateEnum(appState.lang(), app.status) }}
                  </span>
                </td>
                <td>
                  {{ app.resultSummary ?? 'Pending lab verification' }}
                  @if (app.resultFileUrl) {
                    <div>
                      <button type="button" class="btn-sm btn-outline" (click)="downloadFile(app.id)">
                        {{ appState.t().downloadFile }}
                      </button>
                    </div>
                  }
                </td>
                <td class="action-cell">
                  @if (app.status === 'BOOKED') {
                    <button type="button" class="btn-sm btn-outline" (click)="setStatus(app.id, 'CONFIRMED')">{{ appState.t().confirm }}</button>
                  }
                  @if (app.status === 'BOOKED' || app.status === 'CONFIRMED') {
                    <button type="button" class="btn-sm btn-outline" (click)="setStatus(app.id, 'SAMPLE_COLLECTED')">Sample Collected</button>
                  }
                  @if (app.status !== 'COMPLETED' && app.status !== 'CANCELLED') {
                    <button type="button" class="btn-sm btn-primary" (click)="openResultModal(app)">
                      Publish Result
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

    @if (editingAppointment(); as target) {
      <div class="modal-backdrop" (click)="editingAppointment.set(null)">
        <section class="result-modal" role="dialog" aria-modal="true" aria-label="Publish Lab Result" (click)="$event.stopPropagation()">
          <div class="panel-header">
            <div>
              <h2>Publish Laboratory Result — {{ target.serviceName ?? target.id.slice(0, 8) }}</h2>
              <p class="panel-sub">{{ appState.t().labSafetyDisclaimer }}</p>
            </div>
            <button type="button" class="btn-sm btn-outline" (click)="editingAppointment.set(null)">{{ appState.t().close }}</button>
          </div>
          <div class="modal-form">
            <label>
              <span>{{ appState.t().colResultSummary }}</span>
              <textarea rows="3" [(ngModel)]="resultSummaryDraft" placeholder="Enter structured clinical summary (e.g., Hemoglobin 13.8 g/dL; Troponin-I < 0.01 ng/mL)"></textarea>
            </label>
            <div class="metrics-row">
              <input type="text" [(ngModel)]="metricKey1" placeholder="Metric name (e.g., Troponin-I)" />
              <input type="text" [(ngModel)]="metricVal1" placeholder="Value & unit (e.g., 0.01 ng/mL)" />
            </div>
            <label>
              <span>{{ appState.t().uploadFile }} (PDF / PNG / JPEG ≤ 10 MB)</span>
              <input type="file" accept=".pdf,image/png,image/jpeg" (change)="onFileSelected($event)" />
            </label>
            <div class="action-cell">
              <button type="button" class="btn-primary" [disabled]="!resultSummaryDraft.trim()" (click)="submitResult()">
                {{ appState.t().submit }}
              </button>
              <button type="button" class="btn-outline" (click)="editingAppointment.set(null)">
                {{ appState.t().cancel }}
              </button>
            </div>
          </div>
        </section>
      </div>
    }
  `,
  styles: [
    `
      .lab-create-row,
      .metrics-row {
        display: flex;
        flex-wrap: wrap;
        gap: 8px;
        align-items: center;
        margin-bottom: 12px;
      }
      .lab-create-row input[type='text'],
      .metrics-row input,
      .modal-form textarea {
        padding: 8px 10px;
        border: 1px solid #cbd5e1;
        border-radius: 8px;
        font-size: 13px;
      }
      .inline-check {
        display: inline-flex;
        align-items: center;
        gap: 5px;
        font-size: 12.5px;
        font-weight: 600;
      }
      .modal-backdrop {
        position: fixed;
        inset: 0;
        background: rgba(15, 23, 42, 0.55);
        display: grid;
        place-items: center;
        z-index: 50;
        padding: 16px;
      }
      .result-modal {
        background: #fff;
        border-radius: 16px;
        padding: 22px;
        width: min(560px, 100%);
        box-shadow: var(--sa-shadow-lg);
      }
      .modal-form {
        display: flex;
        flex-direction: column;
        gap: 12px;
      }
      .modal-form label {
        display: flex;
        flex-direction: column;
        gap: 6px;
        font-size: 13px;
        font-weight: 700;
      }
    `,
  ],
})
export class LaboratoryPortalComponent implements OnInit, OnDestroy {
  readonly laboratories = signal<LaboratoryItem[]>([]);
  readonly selectedLabId = signal<string>('');
  readonly activeLab = signal<LaboratoryItem | null>(null);
  readonly services = signal<LabServiceItem[]>([]);
  readonly appointments = signal<LabAppointmentItem[]>([]);
  readonly editingAppointment = signal<LabAppointmentItem | null>(null);

  newSvcName = '';
  newSvcCategory = 'DIAGNOSTIC';
  newSvcPrep = '';
  newSvcHours = 4;
  newSvcPrice = 150;
  newSvcHome = true;

  resultSummaryDraft = '';
  metricKey1 = 'Parameter';
  metricVal1 = '';
  selectedFile: File | null = null;

  readonly formatTime = formatTime;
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
    this.api.getLaboratories().subscribe({
      next: (list) => {
        this.laboratories.set(list);
        const myId = this.auth.currentUser()?.id;
        const owned = list.find((l) => l.ownerUserId === myId) ?? list[0];
        if (owned) {
          this.selectLab(this.selectedLabId() || owned.id);
        }
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to load laboratories.', this.auth.apiBase),
    });

    this.api.getAllLabAppointments().subscribe({
      next: (list) => this.appointments.set(list),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load lab appointments.', this.auth.apiBase),
    });
  }

  selectLab(labId: string): void {
    this.selectedLabId.set(labId);
    this.activeLab.set(this.laboratories().find((l) => l.id === labId) ?? null);
    if (labId) {
      this.realtime.subscribePortalTopic('laboratory', labId);
      this.api.getLabServices(labId).subscribe({
        next: (svcs) => this.services.set(svcs),
        error: (err) => this.appState.handleHttpError(err, 'Failed to load lab services.', this.auth.apiBase),
      });
    }
  }

  createService(): void {
    const labId = this.selectedLabId();
    if (!labId || !this.newSvcName.trim()) return;
    this.api
      .createLabService(labId, {
        serviceName: this.newSvcName.trim(),
        category: this.newSvcCategory.trim() || undefined,
        preparationInstructions: this.newSvcPrep.trim() || undefined,
        turnaroundHours: Number(this.newSvcHours || 4),
        price: Number(this.newSvcPrice || 0),
        homeCollectionSupported: this.newSvcHome,
        available: true,
      })
      .subscribe({
        next: () => {
          this.newSvcName = '';
          this.newSvcPrep = '';
          this.appState.showBanner('Laboratory test added to catalog.', 'success');
          this.selectLab(labId);
        },
        error: (err) => this.appState.handleHttpError(err, 'Failed to create lab service.', this.auth.apiBase),
      });
  }

  toggleServiceFlag(svc: LabServiceItem, field: 'available' | 'homeCollectionSupported'): void {
    this.api
      .updateLabService(svc.laboratoryId, svc.id, { [field]: !svc[field] })
      .subscribe({
        next: () => {
          this.appState.showBanner('Laboratory service updated.', 'success');
          this.selectLab(svc.laboratoryId);
        },
        error: (err) => this.appState.handleHttpError(err, 'Failed to update lab service.', this.auth.apiBase),
      });
  }

  setStatus(appId: string, status: string): void {
    this.api.updateLabAppointmentStatus(appId, status).subscribe({
      next: () => {
        this.appState.showBanner(`Lab appointment marked ${status}.`, 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to update lab appointment.', this.auth.apiBase),
    });
  }

  openResultModal(app: LabAppointmentItem): void {
    this.editingAppointment.set(app);
    this.resultSummaryDraft = app.resultSummary ?? '';
    this.metricKey1 = 'Parameter';
    this.metricVal1 = '';
    this.selectedFile = null;
  }

  onFileSelected(event: Event): void {
    const input = event.target as HTMLInputElement;
    this.selectedFile = input.files && input.files.length > 0 ? input.files[0] : null;
  }

  submitResult(): void {
    const target = this.editingAppointment();
    if (!target || !this.resultSummaryDraft.trim()) return;
    const metrics =
      this.metricKey1.trim() && this.metricVal1.trim()
        ? { [this.metricKey1.trim()]: this.metricVal1.trim() }
        : undefined;

    this.api.publishLabResult(target.id, this.resultSummaryDraft.trim(), metrics).subscribe({
      next: () => {
        if (this.selectedFile) {
          this.api.uploadLabResultFile(target.id, this.selectedFile).subscribe({
            next: () => {
              this.editingAppointment.set(null);
              this.appState.showBanner('Laboratory result & attachment published.', 'success');
              this.loadAll();
            },
            error: (err) => this.appState.handleHttpError(err, 'Result saved but file upload failed.', this.auth.apiBase),
          });
        } else {
          this.editingAppointment.set(null);
          this.appState.showBanner('Laboratory report published and marked COMPLETED.', 'success');
          this.loadAll();
        }
      },
      error: (err) => this.appState.handleHttpError(err, 'Unable to publish laboratory result.', this.auth.apiBase),
    });
  }

  downloadFile(appId: string): void {
    this.api.downloadLabResultFile(appId).subscribe({
      next: (blob) => triggerBlobDownload(blob, `lab-result-${appId.slice(0, 8)}.pdf`),
      error: (err) => this.appState.handleHttpError(err, 'Unable to download lab result file.', this.auth.apiBase),
    });
  }
}
