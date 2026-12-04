import { Component, OnInit, computed, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { AppStateService } from '../../core/app-state.service';
import { AuthService } from '../../core/auth.service';
import { EccApiService } from '../../core/ecc-api.service';
import {
  AdminOverview,
  AdminUserSummary,
  AdminVolunteerSummary,
  AuditLogEntry,
  PendingOrganizationItem,
} from '../../core/ecc.models';
import { formatTime, safeRoles, statusClass } from '../../core/format.utils';
import { translateEnum } from '../../core/i18n';

const ALL_ROLES = [
  'USER',
  'VOLUNTEER',
  'EMS',
  'ADMIN',
  'HOSPITAL',
  'PHARMACIST',
  'LAB_STAFF',
  'BLOOD_BANK_STAFF',
  'DOCTOR',
] as const;

@Component({
  selector: 'app-admin-portal',
  standalone: true,
  imports: [CommonModule, FormsModule],
  template: `
    @if (overview(); as ov) {
      <section class="kpi-grid">
        <div class="kpi-card accent-blue">
          <div class="kpi-head"><div class="kpi-title">Total Users</div></div>
          <div class="kpi-num">{{ ov.totalUsers }}</div>
          <div class="kpi-meta">{{ ov.totalVolunteers }} Volunteers ({{ ov.pendingVolunteerVerifications }} pending)</div>
        </div>
        <div class="kpi-card accent-red">
          <div class="kpi-head"><div class="kpi-title">{{ appState.t().kpiActiveSos }}</div></div>
          <div class="kpi-num">{{ ov.activeIncidents }}</div>
          <div class="kpi-meta">{{ ov.totalHospitals }} Hospitals</div>
        </div>
        <div class="kpi-card accent-teal">
          <div class="kpi-head"><div class="kpi-title">{{ appState.t().kpiFleetAeds }}</div></div>
          <div class="kpi-num">{{ ov.totalAmbulances }} / {{ ov.totalAeds }}</div>
          <div class="kpi-meta">{{ appState.t().kpiFleetMeta }}</div>
        </div>
        <div class="kpi-card accent-amber">
          <div class="kpi-head"><div class="kpi-title">Pending Orgs</div></div>
          <div class="kpi-num">{{ pendingOrgs().length }}</div>
          <div class="kpi-meta">Verification Queue</div>
        </div>
      </section>
    }

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>Organization Verification Queue</h2>
          <p class="panel-sub">Approve or reject pending hospital partner, pharmacy, blood bank, laboratory, or provider registrations.</p>
        </div>
        <span class="status-pill status-warning">{{ pendingOrgs().length }} Pending</span>
      </div>
      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">{{ appState.t().colType }}</th>
              <th scope="col">{{ appState.t().colName }}</th>
              <th scope="col">{{ appState.t().colEmail }}</th>
              <th scope="col">{{ appState.t().colStatus }}</th>
              <th scope="col">{{ appState.t().colActions }}</th>
            </tr>
          </thead>
          <tbody>
            @for (org of pendingOrgs(); track org.id) {
              <tr>
                <td><span class="rbac-tag">{{ org.orgType }}</span></td>
                <td>
                  <strong>{{ org.name }}</strong>
                  <div class="muted">{{ org.address ?? org.registrationNumber ?? '—' }}</div>
                </td>
                <td class="mono">{{ org.ownerEmail ?? '—' }}</td>
                <td><span class="status-pill" [ngClass]="statusClass(org.status)">{{ translateEnum(appState.lang(), org.status) }}</span></td>
                <td class="action-cell">
                  <button type="button" class="btn-sm btn-primary" (click)="verifyOrg(org, true)">{{ appState.t().approve }}</button>
                  <button type="button" class="btn-sm btn-outline" (click)="verifyOrg(org, false)">{{ appState.t().reject }}</button>
                </td>
              </tr>
            } @empty {
              <tr><td colspan="5" class="empty-cell">{{ appState.t().noData }}</td></tr>
            }
          </tbody>
        </table>
      </div>
    </section>

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>Create Verified Hospital</h2>
          <p class="panel-sub">Register a verified hospital directly into Smart ER routing.</p>
        </div>
      </div>
      <div class="create-hosp-row">
        <input type="text" [(ngModel)]="newHospName" placeholder="Hospital name" />
        <input type="number" step="0.0001" [(ngModel)]="newHospLat" placeholder="Latitude" />
        <input type="number" step="0.0001" [(ngModel)]="newHospLon" placeholder="Longitude" />
        <input type="text" [(ngModel)]="newHospSpecs" placeholder="Specialties (CARDIOLOGY,TRAUMA)" />
        <input type="text" [(ngModel)]="newHospRes" placeholder="Resources (CATH_LAB,ICU)" />
        <button type="button" class="btn-sm btn-primary" [disabled]="!newHospName.trim()" (click)="createHospital()">Create Hospital</button>
      </div>
    </section>

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>Registered Platform Accounts &amp; 9-Role RBAC Matrix</h2>
          <p class="panel-sub">Enable/disable accounts and manage server-enforced roles.</p>
        </div>
        <div class="panel-controls">
          <input
            type="search"
            class="search-input"
            [ngModel]="userFilter()"
            (ngModelChange)="userFilter.set($event)"
            placeholder="Search name, email, or role..."
            aria-label="Filter users"
          />
          <span class="status-pill status-info">{{ users().length }} Accounts</span>
        </div>
      </div>
      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">{{ appState.t().colName }}</th>
              <th scope="col">{{ appState.t().colEmail }}</th>
              <th scope="col">{{ appState.t().colAssignedRoles }}</th>
              <th scope="col">{{ appState.t().colStatus }}</th>
              <th scope="col">{{ appState.t().colActions }}</th>
            </tr>
          </thead>
          <tbody>
            @for (u of filteredUsers(); track u.id) {
              <tr>
                <td><strong>{{ u.displayName }}</strong></td>
                <td class="mono">{{ u.email }}</td>
                <td>
                  <div class="role-pill-row">
                    @for (r of safeRoles(u.roles); track r) {
                      <span class="rbac-tag">{{ r }}</span>
                    }
                  </div>
                </td>
                <td>
                  <span class="status-pill" [ngClass]="u.enabled ? 'status-success' : 'status-critical'">
                    {{ u.enabled ? 'ACTIVE' : 'DISABLED' }}
                  </span>
                </td>
                <td class="action-cell">
                  <button type="button" class="btn-sm btn-outline" (click)="toggleUserEnabled(u)">
                    {{ u.enabled ? 'Disable' : 'Enable' }}
                  </button>
                  <select [ngModel]="rolePickByUser[u.id] ?? ''" (ngModelChange)="rolePickByUser[u.id] = $event" aria-label="Add role">
                    <option value="">+ Role</option>
                    @for (r of allRoles; track r) {
                      <option [value]="r">{{ r }}</option>
                    }
                  </select>
                  <button type="button" class="btn-sm btn-primary" [disabled]="!rolePickByUser[u.id]" (click)="addRoleToUser(u)">Add</button>
                </td>
              </tr>
            } @empty {
              <tr><td colspan="5" class="empty-cell">{{ appState.t().noData }}</td></tr>
            }
          </tbody>
        </table>
      </div>
    </section>

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>Field Volunteer Verification Roster</h2>
          <p class="panel-sub">Approve certified first-aid volunteers for Smart Dispatch eligibility.</p>
        </div>
        <span class="status-pill status-info">{{ volunteers().length }} Responders</span>
      </div>
      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">{{ appState.t().colResponderName }}</th>
              <th scope="col">{{ appState.t().colEmail }}</th>
              <th scope="col">{{ appState.t().colVerified }}</th>
              <th scope="col">{{ appState.t().colAvailability }}</th>
              <th scope="col">{{ appState.t().colAction }}</th>
            </tr>
          </thead>
          <tbody>
            @for (v of volunteers(); track v.userId) {
              <tr>
                <td><strong>{{ v.displayName }}</strong></td>
                <td class="mono">{{ v.email }}</td>
                <td>
                  <span class="status-pill" [ngClass]="v.verified ? 'status-success' : 'status-warning'">
                    {{ v.verified ? 'VERIFIED' : 'PENDING' }}
                  </span>
                </td>
                <td>
                  <span class="status-pill" [ngClass]="v.available ? 'status-info' : 'status-muted'">
                    {{ v.available ? 'Online' : 'Offline' }}
                  </span>
                </td>
                <td>
                  @if (!v.verified) {
                    <button type="button" class="btn-sm btn-primary" (click)="verifyVolunteer(v.userId)">
                      Verify Volunteer
                    </button>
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

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>Immutable Security &amp; Operational Audit Trail</h2>
          <p class="panel-sub">Latest {{ filteredAuditLogs().length }} traceable events.</p>
        </div>
        <input
          type="search"
          class="search-input"
          [ngModel]="auditFilter()"
          (ngModelChange)="auditFilter.set($event)"
          placeholder="Filter action, entity, traceId..."
          aria-label="Filter audit logs"
        />
      </div>
      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">{{ appState.t().colAction }}</th>
              <th scope="col">{{ appState.t().colEntity }}</th>
              <th scope="col">{{ appState.t().colTimestamp }}</th>
              <th scope="col">{{ appState.t().colTraceId }}</th>
            </tr>
          </thead>
          <tbody>
            @for (log of filteredAuditLogs().slice(0, 30); track log.id) {
              <tr>
                <td><strong>{{ log.action }}</strong></td>
                <td><span class="rbac-tag">{{ log.entityType }}</span></td>
                <td class="muted">{{ formatTime(log.createdAt) }}</td>
                <td class="mono">{{ log.traceId ?? '—' }}</td>
              </tr>
            } @empty {
              <tr><td colspan="4" class="empty-cell">{{ appState.t().noData }}</td></tr>
            }
          </tbody>
        </table>
      </div>
    </section>
  `,
  styles: [
    `
      .create-hosp-row {
        display: flex;
        flex-wrap: wrap;
        gap: 8px;
        align-items: center;
      }
      .create-hosp-row input {
        padding: 8px 10px;
        border: 1px solid #cbd5e1;
        border-radius: 8px;
        font-size: 13px;
      }
    `,
  ],
})
export class AdminPortalComponent implements OnInit {
  readonly overview = signal<AdminOverview | null>(null);
  readonly users = signal<AdminUserSummary[]>([]);
  readonly volunteers = signal<AdminVolunteerSummary[]>([]);
  readonly auditLogs = signal<AuditLogEntry[]>([]);
  readonly pendingOrgs = signal<PendingOrganizationItem[]>([]);

  readonly userFilter = signal<string>('');
  readonly auditFilter = signal<string>('');
  readonly allRoles = ALL_ROLES;
  rolePickByUser: Record<string, string> = {};

  newHospName = '';
  newHospLat = 30.0444;
  newHospLon = 31.2357;
  newHospSpecs = 'CARDIOLOGY,EMERGENCY';
  newHospRes = 'CATH_LAB,EMERGENCY_BAY';

  readonly filteredUsers = computed(() => {
    const q = this.userFilter().trim().toLowerCase();
    const list = this.users();
    if (!q) return list;
    return list.filter((u) => {
      const roles = safeRoles(u.roles).join(' ');
      return `${u.displayName} ${u.email} ${roles}`.toLowerCase().includes(q);
    });
  });

  readonly filteredAuditLogs = computed(() => {
    const q = this.auditFilter().trim().toLowerCase();
    const list = this.auditLogs();
    if (!q) return list;
    return list.filter((l) =>
      `${l.action} ${l.entityType} ${l.traceId ?? ''}`.toLowerCase().includes(q),
    );
  });

  readonly formatTime = formatTime;
  readonly safeRoles = safeRoles;
  readonly statusClass = statusClass;
  readonly translateEnum = translateEnum;

  constructor(
    public readonly auth: AuthService,
    public readonly appState: AppStateService,
    private readonly api: EccApiService,
  ) {}

  ngOnInit(): void {
    this.loadAll();
  }

  loadAll(): void {
    this.api.getAdminOverview().subscribe({
      next: (d) => this.overview.set(d),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load admin overview.', this.auth.apiBase),
    });
    this.api.getAdminUsers().subscribe({
      next: (d) => this.users.set(d),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load users.', this.auth.apiBase),
    });
    this.api.getAdminVolunteers().subscribe({
      next: (d) => this.volunteers.set(d),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load volunteers.', this.auth.apiBase),
    });
    this.api.getAuditLogs().subscribe({
      next: (d) => this.auditLogs.set(d),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load audit logs.', this.auth.apiBase),
    });
    this.api.getPendingOrganizations().subscribe({
      next: (d) => this.pendingOrgs.set(d),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load pending organizations.', this.auth.apiBase),
    });
  }

  verifyOrg(org: PendingOrganizationItem, approved: boolean): void {
    this.api
      .verifyOrganization(org.orgType, org.id, {
        approved,
        notes: approved ? 'Approved via ECC Admin Portal' : 'Rejected via ECC Admin Portal',
        latitude: org.latitude ?? 30.0444,
        longitude: org.longitude ?? 31.2357,
      })
      .subscribe({
        next: (res) => {
          this.appState.showBanner(
            `${res.name} marked ${res.verificationStatus}.`,
            'success',
          );
          this.loadAll();
        },
        error: (err) => this.appState.handleHttpError(err, 'Failed to verify organization.', this.auth.apiBase),
      });
  }

  createHospital(): void {
    const specialties = this.newHospSpecs.split(',').map((s) => s.trim()).filter(Boolean);
    const resources = this.newHospRes.split(',').map((s) => s.trim()).filter(Boolean);
    this.api
      .createHospital({
        name: this.newHospName.trim(),
        latitude: Number(this.newHospLat),
        longitude: Number(this.newHospLon),
        estimatedCongestion: 25,
        specialties,
        resources,
      })
      .subscribe({
        next: (h) => {
          this.newHospName = '';
          this.appState.showBanner(`Hospital "${h.name}" created.`, 'success');
          this.loadAll();
        },
        error: (err) => this.appState.handleHttpError(err, 'Failed to create hospital.', this.auth.apiBase),
      });
  }

  toggleUserEnabled(u: AdminUserSummary): void {
    this.api.updateUserStatus(u.id, !u.enabled).subscribe({
      next: () => {
        this.appState.showBanner(`Account ${u.email} ${!u.enabled ? 'enabled' : 'disabled'}.`, 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to update user status.', this.auth.apiBase),
    });
  }

  addRoleToUser(u: AdminUserSummary): void {
    const newRole = this.rolePickByUser[u.id];
    if (!newRole) return;
    const roles = Array.from(new Set([...safeRoles(u.roles), newRole]));
    this.api.updateUserRoles(u.id, roles).subscribe({
      next: () => {
        this.rolePickByUser[u.id] = '';
        this.appState.showBanner(`Updated roles for ${u.email}.`, 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to update user roles.', this.auth.apiBase),
    });
  }

  verifyVolunteer(userId: string): void {
    this.api.verifyVolunteer(userId).subscribe({
      next: () => {
        this.appState.showBanner('Volunteer verified and cleared for Smart Dispatch.', 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Unable to verify volunteer.', this.auth.apiBase),
    });
  }
}
