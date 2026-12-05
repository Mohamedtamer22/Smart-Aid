import { Injectable, computed, signal } from '@angular/core';
import {
  AppLang,
  DisasterStatus,
  NotificationItem,
  R5_PROTOTYPE_DISCLAIMER,
  R5_PROTOTYPE_DISCLAIMER_AR,
  isNetworkError,
  parseApiErrorMessage,
} from './ecc.models';
import { ECC_I18N } from './i18n';

export interface LiveSosToast {
  incidentId: string;
  title: string;
  body: string;
  actionRoute: string;
  priority: string;
}

@Injectable({ providedIn: 'root' })
export class AppStateService {
  private readonly langStorageKey = 'smartaid_web_lang';
  private readonly muteStorageKey = 'smartaid_web_audio_muted';

  readonly lang = signal<AppLang>(this.loadInitialLang());
  readonly t = computed(() => ECC_I18N[this.lang()]);
  readonly r5Disclaimer = computed(() =>
    this.lang() === 'ar' ? R5_PROTOTYPE_DISCLAIMER_AR : R5_PROTOTYPE_DISCLAIMER,
  );

  readonly statusBanner = signal<string | null>(null);
  readonly bannerTone = signal<'success' | 'error' | 'info'>('success');
  readonly backendOffline = signal<boolean>(false);
  readonly backendOfflineMessage = signal<string | null>(null);
  readonly lastSyncedAt = signal<string>('—');
  readonly refreshing = signal<boolean>(false);
  readonly autoRefresh = signal<boolean>(true);
  readonly sidebarOpen = signal<boolean>(false);

  // Shell badge counts & live state
  readonly liveIncidentCount = signal<number>(0);
  readonly mapMarkerCount = signal<number>(0);
  readonly hospitalCount = signal<number>(0);
  readonly disasterActive = signal<boolean>(false);
  readonly disasterStatus = signal<DisasterStatus | null>(null);

  // Notifications & Audio
  readonly notifications = signal<NotificationItem[]>([]);
  readonly unreadNotificationCount = signal<number>(0);
  readonly notificationsOpen = signal<boolean>(false);
  readonly audioMuted = signal<boolean>(this.loadInitialMuted());
  readonly liveSosAlert = signal<LiveSosToast | null>(null);
  readonly stompState = signal<'connected' | 'reconnecting' | 'disconnected'>('disconnected');

  constructor() {
    this.applyDocumentLang(this.lang());
  }

  setLang(next: AppLang): void {
    this.lang.set(next);
    try {
      if (typeof localStorage !== 'undefined') {
        localStorage.setItem(this.langStorageKey, next);
      }
    } catch {
      // Ignore storage SecurityError in restricted browser contexts.
    }
    this.applyDocumentLang(next);
  }

  toggleAudioMuted(): void {
    const next = !this.audioMuted();
    this.audioMuted.set(next);
    try {
      if (typeof localStorage !== 'undefined') {
        localStorage.setItem(this.muteStorageKey, next ? '1' : '0');
      }
    } catch {
      // Ignore storage errors.
    }
  }

  toggleSidebar(): void {
    this.sidebarOpen.set(!this.sidebarOpen());
  }

  closeSidebar(): void {
    this.sidebarOpen.set(false);
  }

  showBanner(message: string, tone: 'success' | 'error' | 'info' = 'success'): void {
    this.bannerTone.set(tone);
    this.statusBanner.set(message);
  }

  dismissBanner(): void {
    this.statusBanner.set(null);
  }

  markBackendOffline(apiBase?: string): void {
    this.backendOffline.set(true);
    const msg =
      this.lang() === 'ar'
        ? `الخادم غير متصل: خادم Spring Boot${apiBase ? ` (${apiBase})` : ''} غير متاح. جميع سجلات قاعدة البيانات محفوظة بأمان في PostgreSQL.`
        : `Backend offline: Spring Boot server${apiBase ? ` (${apiBase})` : ''} is unreachable. All database records remain safe in PostgreSQL.`;
    this.backendOfflineMessage.set(msg);
    this.showBanner(msg, 'error');
  }

  markBackendOnline(): void {
    if (this.backendOffline()) {
      this.backendOffline.set(false);
      this.backendOfflineMessage.set(null);
    }
  }

  handleHttpError(err: unknown, fallbackMessage?: string, apiBase?: string): void {
    if (isNetworkError(err)) {
      this.markBackendOffline(apiBase);
      return;
    }
    this.showBanner(parseApiErrorMessage(err, fallbackMessage ?? 'Operation failed.'), 'error');
  }

  notifySessionExpired(): void {
    this.showBanner(this.t().sessionExpiredBanner, 'error');
  }

  notifyAccessDenied(): void {
    this.showBanner(this.t().accessDeniedBanner, 'info');
  }

  dismissSosAlert(): void {
    this.liveSosAlert.set(null);
  }

  resetSessionState(): void {
    this.statusBanner.set(null);
    this.backendOffline.set(false);
    this.backendOfflineMessage.set(null);
    this.lastSyncedAt.set('—');
    this.refreshing.set(false);
    this.liveIncidentCount.set(0);
    this.mapMarkerCount.set(0);
    this.hospitalCount.set(0);
    this.disasterActive.set(false);
    this.disasterStatus.set(null);
    this.notifications.set([]);
    this.unreadNotificationCount.set(0);
    this.notificationsOpen.set(false);
    this.liveSosAlert.set(null);
    this.stompState.set('disconnected');
    this.sidebarOpen.set(false);
  }

  private loadInitialLang(): AppLang {
    try {
      if (typeof localStorage !== 'undefined') {
        const stored = localStorage.getItem(this.langStorageKey);
        if (stored === 'ar' || stored === 'en') {
          return stored;
        }
      }
    } catch {
      // Ignore storage access errors.
    }
    return 'en';
  }

  private loadInitialMuted(): boolean {
    try {
      if (typeof localStorage !== 'undefined') {
        return localStorage.getItem(this.muteStorageKey) === '1';
      }
    } catch {
      // Ignore storage access errors.
    }
    return false;
  }

  private applyDocumentLang(lang: AppLang): void {
    if (typeof document !== 'undefined' && document.documentElement) {
      document.documentElement.lang = lang;
      document.documentElement.dir = lang === 'ar' ? 'rtl' : 'ltr';
    }
  }
}
