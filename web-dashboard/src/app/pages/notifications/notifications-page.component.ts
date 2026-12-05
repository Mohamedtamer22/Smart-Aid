import { Component, OnInit, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { Router } from '@angular/router';
import { AppStateService } from '../../core/app-state.service';
import { AuthService } from '../../core/auth.service';
import { NotificationItem, NotificationPreferences } from '../../core/ecc.models';
import { formatTime, priorityClass } from '../../core/format.utils';
import { translateEnum } from '../../core/i18n';
import { NotificationCenterService } from '../../core/notification-center.service';
import { resolveNotificationActionRoute } from '../../core/role-routing';

@Component({
  selector: 'app-notifications-page',
  standalone: true,
  imports: [CommonModule, FormsModule],
  template: `
    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>{{ appState.t().notifTitle }}</h2>
          <p class="panel-sub">
            {{ appState.unreadNotificationCount() }} {{ appState.t().notifUnreadOnly }}
          </p>
        </div>
        <div class="panel-controls">
          <button
            type="button"
            class="btn-sm btn-outline"
            [attr.aria-pressed]="!appState.audioMuted()"
            (click)="appState.toggleAudioMuted()"
          >
            {{ appState.audioMuted() ? appState.t().notifSoundOff : appState.t().notifSoundOn }}
          </button>
          <button type="button" class="btn-sm btn-outline" (click)="reload()">
            {{ appState.t().refreshNow }}
          </button>
          <button type="button" class="btn-sm btn-primary" (click)="notifCenter.markAllRead()">
            {{ appState.t().notifMarkAllRead }}
          </button>
        </div>
      </div>

      <div class="notif-filter-row">
        <label class="inline-check">
          <input type="checkbox" [ngModel]="unreadOnly()" (ngModelChange)="onUnreadChange($event)" />
          <span>{{ appState.t().notifUnreadOnly }}</span>
        </label>
        <select [ngModel]="category()" (ngModelChange)="onCategoryChange($event)" [attr.aria-label]="appState.t().notifAllCategories">
          <option value="">{{ appState.t().notifAllCategories }}</option>
          <option value="EMERGENCY">EMERGENCY</option>
          <option value="HEALTHCARE">HEALTHCARE</option>
          <option value="SYSTEM">SYSTEM</option>
        </select>
      </div>

      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">{{ appState.t().colPriority }}</th>
              <th scope="col">{{ appState.t().colType }}</th>
              <th scope="col">{{ appState.t().notifTitle }}</th>
              <th scope="col">{{ appState.t().colTimestamp }}</th>
              <th scope="col">{{ appState.t().colActions }}</th>
            </tr>
          </thead>
          <tbody>
            @for (item of appState.notifications(); track item.id) {
              <tr [class.row-selected]="!item.read">
                <td>
                  <span class="priority-badge" [ngClass]="priorityClass(item.priority)">
                    {{ translateEnum(appState.lang(), item.priority ?? 'STANDARD') }}
                  </span>
                </td>
                <td class="mono">{{ item.type }}</td>
                <td>
                  <strong>{{ item.title }}</strong>
                  <div class="muted">{{ item.body }}</div>
                </td>
                <td class="muted">{{ formatTime(item.createdAt) }}</td>
                <td class="action-cell">
                  <button type="button" class="btn-sm btn-primary" (click)="open(item)">
                    {{ appState.t().notifOpenTarget }}
                  </button>
                  @if (!item.read) {
                    <button type="button" class="btn-sm btn-outline" (click)="notifCenter.markRead(item.id)">
                      {{ appState.t().notifMarkRead }}
                    </button>
                  }
                </td>
              </tr>
            } @empty {
              <tr><td colspan="5" class="empty-cell">{{ appState.t().notifEmpty }}</td></tr>
            }
          </tbody>
        </table>
      </div>
    </section>

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>{{ appState.t().notifPrefsTitle }}</h2>
        </div>
        <button type="button" class="btn-sm btn-primary" (click)="savePrefs()">
          {{ appState.t().notifSavePrefs }}
        </button>
      </div>
      @if (prefs(); as p) {
        <div class="prefs-grid">
          <label class="inline-check">
            <input type="checkbox" [(ngModel)]="p.pushEnabled" />
            <span>Push / Realtime Alerts</span>
          </label>
          <label class="inline-check">
            <input type="checkbox" [(ngModel)]="p.emergencySoundEnabled" />
            <span>Emergency Alert Sound</span>
          </label>
          <label class="inline-check">
            <input type="checkbox" [(ngModel)]="p.emergencyVibrationEnabled" />
            <span>Emergency Vibration (Mobile)</span>
          </label>
          <label class="inline-check">
            <input type="checkbox" [(ngModel)]="p.bloodDonationAlertsEnabled" />
            <span>Blood Donation Alerts</span>
          </label>
          <label class="inline-check">
            <input type="checkbox" [(ngModel)]="p.pharmacyAlertsEnabled" />
            <span>Pharmacy Order &amp; Donation Alerts</span>
          </label>
          <label class="inline-check">
            <input type="checkbox" [(ngModel)]="p.labAlertsEnabled" />
            <span>Laboratory Result Alerts</span>
          </label>
        </div>
      }
    </section>
  `,
  styles: [
    `
      .notif-filter-row {
        display: flex;
        gap: 12px;
        align-items: center;
        margin-bottom: 14px;
      }
      .notif-filter-row select {
        padding: 7px 10px;
        border-radius: 8px;
        border: 1px solid #cbd5e1;
      }
      .inline-check {
        display: inline-flex;
        align-items: center;
        gap: 8px;
        font-size: 13px;
        font-weight: 600;
      }
      .prefs-grid {
        display: grid;
        grid-template-columns: repeat(auto-fit, minmax(220px, 1fr));
        gap: 12px;
      }
    `,
  ],
})
export class NotificationsPageComponent implements OnInit {
  readonly unreadOnly = signal<boolean>(false);
  readonly category = signal<string>('');
  readonly prefs = signal<NotificationPreferences | null>(null);

  readonly formatTime = formatTime;
  readonly priorityClass = priorityClass;
  readonly translateEnum = translateEnum;

  constructor(
    public readonly appState: AppStateService,
    public readonly notifCenter: NotificationCenterService,
    private readonly auth: AuthService,
    private readonly router: Router,
  ) {}

  ngOnInit(): void {
    this.reload();
    this.notifCenter.loadPreferences((p) => this.prefs.set({ ...p }));
  }

  reload(): void {
    this.notifCenter.refreshInbox(this.unreadOnly(), this.category() || undefined);
  }

  onUnreadChange(val: boolean): void {
    this.unreadOnly.set(val);
    this.reload();
  }

  onCategoryChange(cat: string): void {
    this.category.set(cat);
    this.reload();
  }

  open(item: NotificationItem): void {
    if (!item.read) {
      this.notifCenter.markRead(item.id);
    }
    const target = resolveNotificationActionRoute(item.actionRoute, this.auth.roles());
    void this.router.navigate(target.commands, { queryParams: target.queryParams });
  }

  savePrefs(): void {
    const p = this.prefs();
    if (!p) return;
    this.notifCenter.savePreferences(p, (saved) => this.prefs.set({ ...saved }));
  }
}
