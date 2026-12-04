import { Component, HostListener, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { Router } from '@angular/router';
import { AppStateService } from '../../core/app-state.service';
import { AuthService } from '../../core/auth.service';
import { NotificationItem } from '../../core/ecc.models';
import { formatTime, priorityClass, statusClass } from '../../core/format.utils';
import { translateEnum } from '../../core/i18n';
import { NotificationCenterService } from '../../core/notification-center.service';
import { resolveNotificationActionRoute } from '../../core/role-routing';

@Component({
  selector: 'app-notification-drawer',
  standalone: true,
  imports: [CommonModule, FormsModule],
  template: `
    @if (appState.notificationsOpen()) {
      <div class="drawer-backdrop" (click)="close()"></div>
      <aside
        class="notif-drawer"
        role="dialog"
        aria-modal="true"
        [attr.aria-label]="appState.t().notifTitle"
      >
        <div class="notif-drawer-head">
          <div>
            <h2>{{ appState.t().notifTitle }}</h2>
            <span class="muted">
              {{ appState.unreadNotificationCount() }} {{ appState.t().notifUnreadOnly }}
            </span>
          </div>
          <button type="button" class="btn-sm btn-outline" (click)="close()">
            {{ appState.t().close }}
          </button>
        </div>

        <div class="notif-toolbar">
          <button
            type="button"
            class="btn-sm btn-outline"
            [attr.aria-pressed]="!appState.audioMuted()"
            (click)="appState.toggleAudioMuted()"
          >
            {{ appState.audioMuted() ? appState.t().notifSoundOff : appState.t().notifSoundOn }}
          </button>
          <button type="button" class="btn-sm btn-outline" (click)="requestBrowserAlert()">
            {{ browserPermissionLabel() }}
          </button>
          <button type="button" class="btn-sm btn-primary" (click)="notifCenter.markAllRead()">
            {{ appState.t().notifMarkAllRead }}
          </button>
        </div>

        <div class="notif-filters">
          <label class="inline-check">
            <input type="checkbox" [ngModel]="unreadOnly()" (ngModelChange)="setUnreadOnly($event)" />
            <span>{{ appState.t().notifUnreadOnly }}</span>
          </label>
          <select [ngModel]="category()" (ngModelChange)="setCategory($event)" [attr.aria-label]="appState.t().notifAllCategories">
            <option value="">{{ appState.t().notifAllCategories }}</option>
            <option value="EMERGENCY">EMERGENCY</option>
            <option value="HEALTHCARE">HEALTHCARE</option>
            <option value="SYSTEM">SYSTEM</option>
          </select>
        </div>

        <div class="notif-list">
          @for (item of visibleNotifications(); track item.id) {
            <article class="notif-card" [class.unread]="!item.read">
              <div class="notif-card-top">
                <span class="priority-badge" [ngClass]="priorityClass(item.priority)">
                  {{ translateEnum(appState.lang(), item.priority ?? 'STANDARD') }}
                </span>
                <span class="muted">{{ formatTime(item.createdAt) }}</span>
              </div>
              <h3>{{ item.title }}</h3>
              <p>{{ item.body }}</p>
              <div class="notif-card-actions">
                <button type="button" class="btn-sm btn-primary" (click)="openNotification(item)">
                  {{ appState.t().notifOpenTarget }}
                </button>
                @if (!item.read) {
                  <button type="button" class="btn-sm btn-outline" (click)="notifCenter.markRead(item.id)">
                    {{ appState.t().notifMarkRead }}
                  </button>
                }
              </div>
            </article>
          } @empty {
            <div class="empty-cell">{{ appState.t().notifEmpty }}</div>
          }
        </div>
      </aside>
    }
  `,
  styles: [
    `
      .drawer-backdrop {
        position: fixed;
        inset: 0;
        background: rgba(15, 23, 42, 0.45);
        z-index: 40;
      }
      .notif-drawer {
        position: fixed;
        top: 0;
        inset-inline-end: 0;
        bottom: 0;
        width: min(440px, 100vw);
        background: #fff;
        z-index: 41;
        display: flex;
        flex-direction: column;
        gap: 12px;
        padding: 20px;
        box-shadow: -8px 0 32px rgba(15, 23, 42, 0.22);
        overflow-y: auto;
      }
      .notif-drawer-head {
        display: flex;
        justify-content: space-between;
        align-items: center;
      }
      .notif-drawer-head h2 {
        margin: 0;
        font-size: 18px;
      }
      .notif-toolbar,
      .notif-filters,
      .notif-card-actions {
        display: flex;
        flex-wrap: wrap;
        gap: 8px;
        align-items: center;
      }
      .notif-filters select {
        padding: 6px 10px;
        border-radius: 8px;
        border: 1px solid #cbd5e1;
      }
      .inline-check {
        display: inline-flex;
        align-items: center;
        gap: 6px;
        font-size: 13px;
        font-weight: 600;
      }
      .notif-list {
        display: flex;
        flex-direction: column;
        gap: 10px;
      }
      .notif-card {
        border: 1px solid var(--sa-border);
        border-radius: 12px;
        padding: 12px;
        background: var(--sa-surface-alt);
      }
      .notif-card.unread {
        border-inline-start: 4px solid var(--sa-blue);
        background: #f0f7ff;
      }
      .notif-card-top {
        display: flex;
        justify-content: space-between;
        align-items: center;
        margin-bottom: 6px;
      }
      .notif-card h3 {
        margin: 0 0 4px;
        font-size: 14px;
      }
      .notif-card p {
        margin: 0 0 10px;
        font-size: 12.5px;
        color: #334155;
      }
    `,
  ],
})
export class NotificationDrawerComponent {
  readonly unreadOnly = signal<boolean>(false);
  readonly category = signal<string>('');
  readonly browserPerm = signal<NotificationPermission | 'unsupported'>('default');

  readonly formatTime = formatTime;
  readonly priorityClass = priorityClass;
  readonly statusClass = statusClass;
  readonly translateEnum = translateEnum;

  constructor(
    public readonly appState: AppStateService,
    public readonly notifCenter: NotificationCenterService,
    private readonly auth: AuthService,
    private readonly router: Router,
  ) {
    this.browserPerm.set(this.notifCenter.browserNotificationPermission());
  }

  @HostListener('document:keydown.escape')
  onEscape(): void {
    if (this.appState.notificationsOpen()) {
      this.close();
    }
  }

  visibleNotifications(): NotificationItem[] {
    let list = this.appState.notifications();
    if (this.unreadOnly()) list = list.filter((n) => !n.read);
    const cat = this.category();
    if (cat) list = list.filter((n) => (n.category ?? '').toUpperCase() === cat);
    return list;
  }

  setUnreadOnly(val: boolean): void {
    this.unreadOnly.set(val);
    this.notifCenter.refreshInbox(val, this.category() || undefined);
  }

  setCategory(cat: string): void {
    this.category.set(cat);
    this.notifCenter.refreshInbox(this.unreadOnly(), cat || undefined);
  }

  async requestBrowserAlert(): Promise<void> {
    const res = await this.notifCenter.requestBrowserPermission();
    this.browserPerm.set(res);
  }

  browserPermissionLabel(): string {
    const p = this.browserPerm();
    if (p === 'granted') return this.appState.t().notifBrowserGranted;
    if (p === 'denied') return this.appState.t().notifBrowserDenied;
    return this.appState.t().notifBrowserAsk;
  }

  openNotification(item: NotificationItem): void {
    if (!item.read) {
      this.notifCenter.markRead(item.id);
    }
    const target = resolveNotificationActionRoute(item.actionRoute, this.auth.roles());
    this.close();
    void this.router.navigate(target.commands, { queryParams: target.queryParams });
  }

  close(): void {
    this.appState.notificationsOpen.set(false);
  }
}
