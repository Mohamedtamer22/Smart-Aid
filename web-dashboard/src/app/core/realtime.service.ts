import { Injectable, OnDestroy } from '@angular/core';
import { Client, IMessage, StompSubscription } from '@stomp/stompjs';
import { Subject, firstValueFrom } from 'rxjs';
import { AppStateService } from './app-state.service';
import { AuthService } from './auth.service';
import {
  DisasterBroadcastEnvelope,
  EccIncidentFeedEnvelope,
  PortalQueueEnvelope,
  UserNotificationWsEnvelope,
} from './ecc.models';

export interface StompClientAdapter {
  activate(): void;
  deactivate(): Promise<void> | void;
  subscribe(destination: string, callback: (msg: IMessage) => void): StompSubscription;
}

export type StompClientFactory = (config: {
  brokerURL: string;
  reconnectDelay: number;
  beforeConnect: () => Promise<void> | void;
  onConnect: () => void;
  onDisconnect: () => void;
  onWebSocketClose: () => void;
  onStompError: (frame: unknown) => void;
}) => StompClientAdapter;

function isHeadlessTestRuntime(): boolean {
  const g = globalThis as Record<string, unknown>;
  if (g['__SMARTAID_ENABLE_WS_IN_TEST__'] === true) return false;
  if (g['__SMARTAID_DISABLE_WS__'] === true) return true;
  if (typeof WebSocket === 'undefined') return true;
  if (typeof navigator !== 'undefined' && /jsdom/i.test(navigator.userAgent ?? '')) return true;
  if (typeof process !== 'undefined' && process.env && (process.env['VITEST'] || process.env['NODE_ENV'] === 'test')) {
    return true;
  }
  return false;
}

function parseJwtExpiryEpochSeconds(token: string): number | null {
  const parts = token.split('.');
  if (parts.length !== 3) return null;
  try {
    const base64 = parts[1].replace(/-/g, '+').replace(/_/g, '/');
    const json = atob(base64);
    const payload = JSON.parse(json) as { exp?: unknown };
    return typeof payload.exp === 'number' ? payload.exp : null;
  } catch {
    return null;
  }
}

@Injectable({ providedIn: 'root' })
export class RealtimeService implements OnDestroy {
  private client: StompClientAdapter | null = null;
  private activeUserId: string | null = null;
  private portalTopics = new Set<string>();
  private subscriptions = new Map<string, StompSubscription>();
  private customFactory: StompClientFactory | null = null;

  readonly connected$ = new Subject<boolean>();
  readonly notificationEvents$ = new Subject<UserNotificationWsEnvelope>();
  readonly eccIncidentEvents$ = new Subject<EccIncidentFeedEnvelope>();
  readonly disasterEvents$ = new Subject<DisasterBroadcastEnvelope>();
  readonly portalEvents$ = new Subject<PortalQueueEnvelope>();

  constructor(
    private readonly auth: AuthService,
    private readonly appState: AppStateService,
  ) {}

  setClientFactoryForTest(factory: StompClientFactory | null): void {
    this.customFactory = factory;
  }

  wsUrl(): string {
    const base = this.auth.apiBase.replace(/\/+$/, '');
    if (base.startsWith('https://')) return `wss://${base.slice('https://'.length)}/ws`;
    if (base.startsWith('http://')) return `ws://${base.slice('http://'.length)}/ws`;
    return `${base}/ws`;
  }

  connect(): void {
    const user = this.auth.currentUser();
    if (!user) return;
    if (!this.customFactory && isHeadlessTestRuntime()) {
      this.appState.stompState.set('disconnected');
      return;
    }
    if (this.client && this.activeUserId === user.id) {
      return;
    }

    this.disconnect();
    this.activeUserId = user.id;
    this.appState.stompState.set('reconnecting');

    const factory: StompClientFactory =
      this.customFactory ??
      ((cfg) => {
        const stomp = new Client({
          brokerURL: cfg.brokerURL,
          reconnectDelay: cfg.reconnectDelay,
          heartbeatIncoming: 15000,
          heartbeatOutgoing: 15000,
          beforeConnect: async () => {
            await cfg.beforeConnect();
            const token = this.auth.accessToken();
            stomp.connectHeaders = token ? { Authorization: `Bearer ${token}` } : {};
          },
          onConnect: () => cfg.onConnect(),
          onDisconnect: () => cfg.onDisconnect(),
          onWebSocketClose: () => cfg.onWebSocketClose(),
          onStompError: (frame) => cfg.onStompError(frame),
        });
        return {
          activate: () => stomp.activate(),
          deactivate: () => stomp.deactivate(),
          subscribe: (dest, cb) => stomp.subscribe(dest, cb),
        };
      });

    this.client = factory({
      brokerURL: this.wsUrl(),
      reconnectDelay: 5000,
      beforeConnect: async () => {
        await this.ensureFreshToken();
      },
      onConnect: () => {
        this.appState.stompState.set('connected');
        this.subscribeCoreTopics();
        this.connected$.next(true);
      },
      onDisconnect: () => {
        this.subscriptions.clear();
        this.appState.stompState.set('disconnected');
      },
      onWebSocketClose: () => {
        this.subscriptions.clear();
        if (this.auth.isAuthenticated()) {
          this.appState.stompState.set('reconnecting');
        } else {
          this.appState.stompState.set('disconnected');
        }
      },
      onStompError: () => {
        this.appState.stompState.set('reconnecting');
      },
    });

    this.client.activate();
  }

  async ensureFreshToken(): Promise<string | null> {
    const token = this.auth.accessToken();
    if (!token) return null;
    const exp = parseJwtExpiryEpochSeconds(token);
    const nowSec = Math.floor(Date.now() / 1000);
    if (exp !== null && exp <= nowSec + 20 && this.auth.session()?.refreshToken) {
      try {
        const refreshed = await firstValueFrom(this.auth.refreshToken());
        return refreshed.accessToken;
      } catch {
        return this.auth.accessToken();
      }
    }
    return token;
  }

  subscribePortalTopic(portalType: 'hospital' | 'pharmacy' | 'blood-bank' | 'laboratory' | 'doctor', orgId: string): void {
    if (!orgId) return;
    const topic = `/topic/portals/${portalType}/${orgId}`;
    this.portalTopics.add(topic);
    if (this.client && this.appState.stompState() === 'connected' && !this.subscriptions.has(topic)) {
      this.attachSubscription(topic);
    }
  }

  clearPortalTopics(): void {
    for (const topic of this.portalTopics) {
      const sub = this.subscriptions.get(topic);
      sub?.unsubscribe();
      this.subscriptions.delete(topic);
    }
    this.portalTopics.clear();
  }

  disconnect(): void {
    for (const sub of this.subscriptions.values()) {
      try {
        sub.unsubscribe();
      } catch {
        // Ignore unsubscribe error during teardown.
      }
    }
    this.subscriptions.clear();
    this.portalTopics.clear();
    if (this.client) {
      try {
        void this.client.deactivate();
      } catch {
        // Ignore teardown error.
      }
      this.client = null;
    }
    this.activeUserId = null;
    this.appState.stompState.set('disconnected');
  }

  ngOnDestroy(): void {
    this.disconnect();
  }

  private subscribeCoreTopics(): void {
    const user = this.auth.currentUser();
    if (!user || !this.client) return;

    this.attachSubscription(`/topic/users/${user.id}/notifications`);
    this.attachSubscription('/topic/disaster');

    if (this.auth.hasAnyRole('EMS', 'ADMIN')) {
      this.attachSubscription('/topic/ecc/incidents');
    }

    for (const portalTopic of this.portalTopics) {
      this.attachSubscription(portalTopic);
    }
  }

  private attachSubscription(topic: string): void {
    if (!this.client || this.subscriptions.has(topic)) return;
    const sub = this.client.subscribe(topic, (frame) => {
      this.handleFrame(topic, frame.body);
    });
    this.subscriptions.set(topic, sub);
  }

  handleFrame(topic: string, rawBody: string): void {
    if (!rawBody) return;
    try {
      const parsed = JSON.parse(rawBody) as Record<string, unknown>;
      if (topic.startsWith('/topic/users/') && topic.endsWith('/notifications')) {
        const env = parsed as unknown as UserNotificationWsEnvelope;
        this.notificationEvents$.next(env);
      } else if (topic === '/topic/ecc/incidents') {
        const env = parsed as unknown as EccIncidentFeedEnvelope;
        this.eccIncidentEvents$.next(env);
      } else if (topic === '/topic/disaster') {
        const env = parsed as unknown as DisasterBroadcastEnvelope;
        this.disasterEvents$.next(env);
      } else if (topic.startsWith('/topic/portals/')) {
        const env = parsed as unknown as PortalQueueEnvelope;
        this.portalEvents$.next(env);
      }
    } catch {
      // Ignore malformed JSON frames cleanly.
    }
  }
}
