import { Injectable, OnDestroy } from '@angular/core';
import { Subscription } from 'rxjs';
import { AppStateService } from './app-state.service';
import { AuthService } from './auth.service';
import { EccApiService } from './ecc-api.service';
import {
  EccIncidentFeedEnvelope,
  NotificationItem,
  NotificationPreferences,
  UserNotificationWsEnvelope,
} from './ecc.models';
import { RealtimeService } from './realtime.service';

@Injectable({ providedIn: 'root' })
export class NotificationCenterService implements OnDestroy {
  private readonly seenKeys = new Set<string>();
  private readonly subs = new Subscription();
  private initialized = false;

  constructor(
    private readonly api: EccApiService,
    private readonly auth: AuthService,
    private readonly appState: AppStateService,
    private readonly realtime: RealtimeService,
  ) {}

  init(): void {
    if (this.initialized) return;
    this.initialized = true;

    this.subs.add(
      this.realtime.notificationEvents$.subscribe((env) => this.onUserNotification(env)),
    );
    this.subs.add(
      this.realtime.eccIncidentEvents$.subscribe((env) => this.onEccIncidentFeed(env)),
    );
    this.subs.add(
      this.realtime.disasterEvents$.subscribe((env) => {
        this.appState.disasterActive.set(env.active);
        if (env.active) {
          this.triggerSosBanner(
            'disaster',
            this.appState.lang() === 'ar' ? 'تفعيل وضع الكوارث' : 'DISASTER MODE ACTIVATED',
            `${env.disasterType ?? 'DISASTER'} • ${env.affectedArea ?? ''}`,
            '/disaster',
            'CRITICAL',
          );
        }
      }),
    );
    // STOMP is an acceleration channel, not the source of truth. Every
    // successful (re)connection reconciles the durable inbox and unread
    // count through REST so a socket outage cannot leave operators stale.
    this.subs.add(
      this.realtime.connected$.subscribe((connected) => {
        if (connected) this.refreshInbox();
      }),
    );
  }

  refreshInbox(unreadOnly = false, category?: string): void {
    if (!this.auth.isAuthenticated()) return;
    this.api.getNotifications(unreadOnly, category).subscribe({
      next: (items) => {
        this.appState.notifications.set(items);
        for (const item of items) {
          this.seenKeys.add(item.id);
        }
      },
      error: (err) => this.appState.handleHttpError(err, 'Unable to load notifications.', this.auth.apiBase),
    });

    this.api.getUnreadNotificationCount().subscribe({
      next: (res) => this.appState.unreadNotificationCount.set(res.unreadCount ?? 0),
      error: (err) => this.appState.handleHttpError(err, 'Unable to fetch unread notification count.', this.auth.apiBase),
    });
  }

  markRead(id: string): void {
    this.api.markNotificationRead(id).subscribe({
      next: (updated) => {
        this.appState.notifications.update((list) =>
          list.map((n) => (n.id === id ? { ...n, ...updated, read: true } : n)),
        );
        const unread = this.appState.notifications().filter((n) => !n.read).length;
        this.appState.unreadNotificationCount.set(
          Math.min(unread, Math.max(0, this.appState.unreadNotificationCount() - 1)),
        );
      },
      error: (err) => this.appState.handleHttpError(err, 'Unable to mark notification as read.', this.auth.apiBase),
    });
  }

  markAllRead(): void {
    this.api.markAllNotificationsRead().subscribe({
      next: () => {
        this.appState.notifications.update((list) => list.map((n) => ({ ...n, read: true })));
        this.appState.unreadNotificationCount.set(0);
      },
      error: (err) => this.appState.handleHttpError(err, 'Unable to mark all notifications as read.', this.auth.apiBase),
    });
  }

  loadPreferences(onLoaded: (prefs: NotificationPreferences) => void): void {
    this.api.getNotificationPreferences().subscribe({
      next: onLoaded,
      error: (err) => this.appState.handleHttpError(err, 'Unable to load notification preferences.', this.auth.apiBase),
    });
  }

  savePreferences(prefs: NotificationPreferences, onSaved?: (prefs: NotificationPreferences) => void): void {
    this.api.updateNotificationPreferences(prefs).subscribe({
      next: (saved) => {
        this.appState.showBanner(
          this.appState.lang() === 'ar'
            ? 'تم حفظ تفضيلات الإشعارات بنجاح.'
            : 'Notification preferences saved.',
          'success',
        );
        onSaved?.(saved);
      },
      error: (err) => this.appState.handleHttpError(err, 'Unable to save notification preferences.', this.auth.apiBase),
    });
  }

  browserNotificationPermission(): NotificationPermission | 'unsupported' {
    if (typeof window === 'undefined' || typeof Notification === 'undefined') {
      return 'unsupported';
    }
    return Notification.permission;
  }

  async requestBrowserPermission(): Promise<NotificationPermission | 'unsupported'> {
    if (typeof window === 'undefined' || typeof Notification === 'undefined') {
      return 'unsupported';
    }
    try {
      return await Notification.requestPermission();
    } catch {
      return Notification.permission;
    }
  }

  clearCache(): void {
    this.seenKeys.clear();
  }

  ngOnDestroy(): void {
    this.subs.unsubscribe();
  }

  private onUserNotification(env: UserNotificationWsEnvelope): void {
    const dedupeKey = env.eventKey || env.notificationId;
    if (dedupeKey && this.seenKeys.has(dedupeKey)) {
      this.appState.unreadNotificationCount.set(env.unreadCount ?? this.appState.unreadNotificationCount());
      return;
    }
    if (dedupeKey) this.seenKeys.add(dedupeKey);
    if (env.notificationId) this.seenKeys.add(env.notificationId);

    const item: NotificationItem = {
      id: env.notificationId,
      type: env.notificationType || env.eventType,
      title: env.title,
      body: env.body,
      read: env.read,
      createdAt: env.createdAt,
      category: env.category,
      priority: env.priority,
      entityType: env.entityType,
      entityId: env.entityId,
      actionRoute: env.actionRoute,
    };

    this.appState.notifications.update((curr) => [
      item,
      ...curr.filter((existing) => existing.id !== item.id),
    ]);
    this.appState.unreadNotificationCount.set(
      typeof env.unreadCount === 'number'
        ? env.unreadCount
        : this.appState.unreadNotificationCount() + (item.read ? 0 : 1),
    );

    const priority = (env.priority ?? '').toUpperCase();
    if (priority === 'CRITICAL' || priority === 'HIGH' || env.notificationType?.includes('SOS')) {
      this.triggerSosBanner(
        env.entityId || env.notificationId,
        env.title,
        env.body,
        env.actionRoute || '/notifications',
        priority || 'HIGH',
      );
    }
  }

  private onEccIncidentFeed(env: EccIncidentFeedEnvelope): void {
    if (env.eventType === 'INCIDENT_CREATED' || env.priority === 'CRITICAL') {
      const key = `ecc:${env.eventType}:${env.incidentId}`;
      if (!this.seenKeys.has(key)) {
        this.seenKeys.add(key);
        this.triggerSosBanner(
          env.incidentId,
          `${env.emergencyType} (${env.priority})`,
          `Incident ${env.incidentId.slice(0, 8)} • ${env.status}`,
          `/ecc?incident=${env.incidentId}`,
          env.priority,
        );
      }
    }
  }

  private triggerSosBanner(
    incidentId: string,
    title: string,
    body: string,
    actionRoute: string,
    priority: string,
  ): void {
    this.appState.liveSosAlert.set({ incidentId, title, body, actionRoute, priority });
    if (!this.appState.audioMuted()) {
      this.playAlertChime();
    }
    this.showBrowserNotification(title, body);
  }

  private playAlertChime(): void {
    try {
      const g = globalThis as unknown as {
        AudioContext?: typeof AudioContext;
        webkitAudioContext?: typeof AudioContext;
      };
      const Ctx = g.AudioContext || g.webkitAudioContext;
      if (!Ctx) return;
      const ctx = new Ctx();
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(880, ctx.currentTime);
      gain.gain.setValueAtTime(0.08, ctx.currentTime);
      gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.28);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start();
      osc.stop(ctx.currentTime + 0.3);
    } catch {
      // Ignore Web Audio restrictions in headless/autoplay-blocked environments.
    }
  }

  private showBrowserNotification(title: string, body: string): void {
    try {
      if (typeof window !== 'undefined' && typeof Notification !== 'undefined' && Notification.permission === 'granted') {
        new Notification(title, { body });
      }
    } catch {
      // Ignore Notification constructor errors in restricted contexts.
    }
  }
}
