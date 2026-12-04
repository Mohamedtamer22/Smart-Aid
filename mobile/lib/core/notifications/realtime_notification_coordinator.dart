import 'dart:collection';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stomp_dart_client/stomp_dart_client.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/auth/auth_repository.dart';
import '../../features/notifications/notifications_controller.dart';
import '../../features/notifications/notifications_repository.dart';
import '../network/incident_socket.dart';
import 'local_notification_service.dart';

class NotificationDeduplicator {
  NotificationDeduplicator({this.maxEntries = 500});

  final int maxEntries;
  final Queue<String> _order = Queue<String>();
  final Set<String> _seen = <String>{};

  bool markSeenIfNew(String? key) {
    if (key == null || key.isEmpty) return true;
    if (_seen.contains(key)) return false;
    _seen.add(key);
    _order.addLast(key);
    while (_order.length > maxEntries) {
      final oldest = _order.removeFirst();
      _seen.remove(oldest);
    }
    return true;
  }
}

/// Manages the authenticated per-user + disaster STOMP subscription lifecycle,
/// duplicate protection, REST resync on reconnect, and foreground local alerts.
class RealtimeNotificationCoordinator {
  RealtimeNotificationCoordinator(this._ref);

  final Ref _ref;
  StompClient? _client;
  String? _activeUserId;
  final NotificationDeduplicator _dedup = NotificationDeduplicator();
  final List<void Function(Map<String, dynamic> disaster)> _disasterListeners =
      [];

  void addDisasterListener(void Function(Map<String, dynamic>) listener) {
    _disasterListeners.add(listener);
  }

  void removeDisasterListener(void Function(Map<String, dynamic>) listener) {
    _disasterListeners.remove(listener);
  }

  bool get _isTestEnv {
    try {
      return !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  void syncSession(Session? session) {
    if (_isTestEnv) return;
    final userId = session?.resolvedUserId;
    if (session == null || userId == null || userId.isEmpty) {
      disconnect();
      return;
    }
    if (_activeUserId == userId && _client?.isActive == true) {
      return;
    }
    disconnect();
    _activeUserId = userId;
    _ref.read(localNotificationServiceProvider).ensureInitialized();

    final upperRoles = session.roles.map((r) => r.toUpperCase()).toSet();
    final isEmsOrAdmin =
        upperRoles.contains('EMS') || upperRoles.contains('ADMIN');

    try {
      _client =
          _ref
              .read(incidentSocketProvider)
              .subscribeUserAndDisaster(
                accessToken: session.accessToken,
                userId: userId,
                subscribeEccFeed: isEmsOrAdmin,
                onUserNotification: _handleUserNotification,
                onDisasterBroadcast: _handleDisasterBroadcast,
                onResyncRequired: () {
                  _ref.invalidate(notificationsProvider);
                },
              )
            ..activate();
    } catch (_) {
      // REST polling/refresh remains available when WebSocket cannot connect.
    }
  }

  void _handleUserNotification(Map<String, dynamic> payload) {
    final dedupKey =
        payload['eventKey']?.toString() ??
        payload['notificationId']?.toString() ??
        payload['id']?.toString();
    if (!_dedup.markSeenIfNew(dedupKey)) return;

    final notif = AppNotification.fromJson(payload);
    _ref.read(notificationsProvider.notifier).upsertRealtime(notif);

    final prefs =
        _ref.read(notificationPreferencesProvider).value ??
        const NotificationPreferences();
    _ref
        .read(localNotificationServiceProvider)
        .showNotification(notif, prefs: prefs);
  }

  void _handleDisasterBroadcast(Map<String, dynamic> payload) {
    final dedupKey =
        payload['eventKey']?.toString() ??
        'disaster:${payload['eventType']}:${payload['activatedAt']}';
    if (!_dedup.markSeenIfNew(dedupKey)) return;

    for (final listener in List.of(_disasterListeners)) {
      listener(payload);
    }

    final active = payload['active'] as bool? ?? false;
    final level = payload['disasterLevel']?.toString() ?? '';
    final area = payload['affectedArea']?.toString() ?? '';
    final notif = AppNotification(
      id: dedupKey,
      type: 'DISASTER_ALERT',
      read: false,
      createdAt: DateTime.now().toUtc(),
      title: active ? 'Disaster Mode Active ($level)' : 'Disaster Mode Cleared',
      body: area.isNotEmpty
          ? '$area — ${payload['disasterType'] ?? 'MCI'}'
          : (payload['disasterType']?.toString() ?? 'Disaster broadcast'),
      category: 'EMERGENCY',
      priority: 'CRITICAL',
      actionRoute: '/disaster',
    );
    final prefs =
        _ref.read(notificationPreferencesProvider).value ??
        const NotificationPreferences();
    _ref
        .read(localNotificationServiceProvider)
        .showNotification(notif, prefs: prefs);
  }

  void disconnect() {
    _client?.deactivate();
    _client = null;
    _activeUserId = null;
  }
}

final realtimeNotificationCoordinatorProvider =
    Provider<RealtimeNotificationCoordinator>((ref) {
      final coordinator = RealtimeNotificationCoordinator(ref);
      ref.listen<AsyncValue<Session?>>(sessionControllerProvider, (_, next) {
        coordinator.syncSession(next.value);
      }, fireImmediately: true);
      ref.onDispose(coordinator.disconnect);
      return coordinator;
    });
