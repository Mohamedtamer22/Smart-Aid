import { of, Subject } from 'rxjs';
import { describe, expect, it, vi } from 'vitest';
import { AppStateService } from './app-state.service';
import { AuthService } from './auth.service';
import { EccApiService } from './ecc-api.service';
import {
  DisasterBroadcastEnvelope,
  EccIncidentFeedEnvelope,
  UserNotificationWsEnvelope,
} from './ecc.models';
import { NotificationCenterService } from './notification-center.service';
import { RealtimeService } from './realtime.service';

describe('NotificationCenterService', () => {
  it('reconciles the persisted inbox and unread count after a STOMP reconnection', () => {
    const notificationEvents$ = new Subject<UserNotificationWsEnvelope>();
    const eccIncidentEvents$ = new Subject<EccIncidentFeedEnvelope>();
    const disasterEvents$ = new Subject<DisasterBroadcastEnvelope>();
    const connected$ = new Subject<boolean>();
    const realtime = {
      notificationEvents$,
      eccIncidentEvents$,
      disasterEvents$,
      connected$,
    } as unknown as RealtimeService;
    const api = {
      getNotifications: vi.fn(() =>
        of([
          {
            id: 'notif-1',
            type: 'EMERGENCY_ALERT',
            title: 'Emergency update',
            body: 'A persisted update is available.',
            read: false,
            createdAt: '2026-12-04T14:00:00Z',
          },
        ]),
      ),
      getUnreadNotificationCount: vi.fn(() => of({ unreadCount: 1 })),
    } as unknown as EccApiService;
    const auth = {
      isAuthenticated: () => true,
      apiBase: 'http://localhost:8080',
    } as unknown as AuthService;
    const appState = new AppStateService();
    const service = new NotificationCenterService(api, auth, appState, realtime);

    service.init();
    connected$.next(true);

    expect(api.getNotifications).toHaveBeenCalledWith(false, undefined);
    expect(api.getUnreadNotificationCount).toHaveBeenCalledTimes(1);
    expect(appState.notifications().map((item) => item.id)).toEqual(['notif-1']);
    expect(appState.unreadNotificationCount()).toBe(1);
  });

  it('deduplicates a repeated realtime notification event', () => {
    const notificationEvents$ = new Subject<UserNotificationWsEnvelope>();
    const realtime = {
      notificationEvents$,
      eccIncidentEvents$: new Subject<EccIncidentFeedEnvelope>(),
      disasterEvents$: new Subject<DisasterBroadcastEnvelope>(),
      connected$: new Subject<boolean>(),
    } as unknown as RealtimeService;
    const api = {
      getNotifications: vi.fn(() => of([])),
      getUnreadNotificationCount: vi.fn(() => of({ unreadCount: 0 })),
    } as unknown as EccApiService;
    const auth = {
      isAuthenticated: () => true,
      apiBase: 'http://localhost:8080',
    } as unknown as AuthService;
    const appState = new AppStateService();
    const service = new NotificationCenterService(api, auth, appState, realtime);
    service.init();
    const event: UserNotificationWsEnvelope = {
      notificationId: 'notif-2', eventId: 'event-2', eventKey: 'SOS_CREATED:incident-2:v1',
      eventType: 'SOS_CREATED', notificationType: 'EMERGENCY_ALERT', category: 'EMERGENCY',
      priority: 'CRITICAL', title: 'Emergency alert', body: 'Open the authorized incident view.',
      entityType: 'INCIDENT', entityId: 'incident-2', actionRoute: '/emergencies/incident-2',
      unreadCount: 1, read: false, createdAt: '2026-12-04T14:00:00Z',
    };

    notificationEvents$.next(event);
    notificationEvents$.next(event);

    expect(appState.notifications()).toHaveLength(1);
    expect(appState.unreadNotificationCount()).toBe(1);
  });
});
