import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/notifications/notifications_repository.dart';

class SmartAidNotificationChannels {
  const SmartAidNotificationChannels._();

  static const String emergencyCritical = 'smartaid_emergency_critical';
  static const String careUpdates = 'smartaid_care_updates';
  static const String systemAlerts = 'smartaid_system_alerts';

  static String channelForNotification({String? category, String? priority}) {
    final cat = (category ?? '').toUpperCase();
    final prio = (priority ?? '').toUpperCase();
    if (cat == 'EMERGENCY' || prio == 'CRITICAL' || prio == 'HIGH') {
      return emergencyCritical;
    }
    if (cat == 'HEALTHCARE' || cat == 'CARE') {
      return careUpdates;
    }
    return systemAlerts;
  }
}

/// Guards FCM initialization when google-services.json is not provisioned locally.
class PushMessagingGuard {
  const PushMessagingGuard._();

  static const bool isFcmConfigured = false;
  static const String mode = 'LOCAL_SANDBOX';
}

abstract class LocalNotificationBridge {
  Future<void> initialize();
  Future<void> show({
    required int id,
    required String channelId,
    required String title,
    required String body,
    required bool playSound,
    required bool enableVibration,
    String? payload,
  });
}

class FlutterLocalNotificationBridge implements LocalNotificationBridge {
  FlutterLocalNotificationBridge([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  static const _channels = <AndroidNotificationChannel>[
    AndroidNotificationChannel(
      SmartAidNotificationChannels.emergencyCritical,
      'Emergency Critical Alerts',
      description: 'High-priority SOS, dispatch, and disaster alerts.',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    ),
    AndroidNotificationChannel(
      SmartAidNotificationChannels.careUpdates,
      'Healthcare & Care Updates',
      description: 'Pharmacy, blood bank, lab, and doctor appointment updates.',
      importance: Importance.high,
      playSound: true,
      enableVibration: true,
    ),
    AndroidNotificationChannel(
      SmartAidNotificationChannels.systemAlerts,
      'System Alerts',
      description: 'Account, verification, and platform notices.',
      importance: Importance.defaultImportance,
      playSound: false,
      enableVibration: false,
    ),
  ];

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);
    await _plugin.initialize(initSettings);

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidPlugin != null) {
      for (final channel in _channels) {
        await androidPlugin.createNotificationChannel(channel);
      }
      await androidPlugin.requestNotificationsPermission();
    }
    _initialized = true;
  }

  @override
  Future<void> show({
    required int id,
    required String channelId,
    required String title,
    required String body,
    required bool playSound,
    required bool enableVibration,
    String? payload,
  }) async {
    await initialize();
    final isEmergency =
        channelId == SmartAidNotificationChannels.emergencyCritical;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        isEmergency
            ? 'Emergency Critical Alerts'
            : channelId == SmartAidNotificationChannels.careUpdates
            ? 'Healthcare & Care Updates'
            : 'System Alerts',
        importance: isEmergency
            ? Importance.max
            : channelId == SmartAidNotificationChannels.careUpdates
            ? Importance.high
            : Importance.defaultImportance,
        priority: isEmergency ? Priority.max : Priority.high,
        playSound: playSound,
        enableVibration: enableVibration,
      ),
    );
    await _plugin.show(id, title, body, details, payload: payload);
  }
}

class LocalNotificationService {
  LocalNotificationService({LocalNotificationBridge? bridge})
    : _bridge = bridge ?? FlutterLocalNotificationBridge();

  final LocalNotificationBridge _bridge;
  bool _initialized = false;

  bool get _isTestEnv {
    try {
      return !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  Future<void> ensureInitialized() async {
    if (_initialized || _isTestEnv || kIsWeb) return;
    try {
      await _bridge.initialize();
      _initialized = true;
    } catch (_) {
      // Never crash app startup if notification plugin is unavailable on host OS.
    }
  }

  Future<bool> showNotification(
    AppNotification notification, {
    NotificationPreferences prefs = const NotificationPreferences(),
    DateTime? now,
  }) async {
    if (!prefs.pushEnabled) return false;
    final channelId = SmartAidNotificationChannels.channelForNotification(
      category: notification.category,
      priority: notification.priority,
    );
    final isEmergency =
        channelId == SmartAidNotificationChannels.emergencyCritical;
    final inQuietHours = !isEmergency && _isWithinQuietHours(prefs, now);
    if (inQuietHours) return false;

    if (_isTestEnv && _bridge is FlutterLocalNotificationBridge) {
      return false;
    }

    final playSound = isEmergency
        ? prefs.emergencySoundEnabled
        : channelId == SmartAidNotificationChannels.careUpdates;
    final vibrate = isEmergency
        ? prefs.emergencyVibrationEnabled
        : channelId == SmartAidNotificationChannels.careUpdates;

    try {
      await _bridge.show(
        id: notification.id.hashCode & 0x7fffffff,
        channelId: channelId,
        title: notification.title ?? notification.type,
        body: notification.body ?? 'Smart Aid update',
        playSound: playSound,
        enableVibration: vibrate,
        payload: notification.actionRoute,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  static bool _isWithinQuietHours(NotificationPreferences prefs, DateTime? now) {
    if (!prefs.quietHoursEnabled) return false;
    final startMin = _parseMinutes(prefs.quietHoursStart);
    final endMin = _parseMinutes(prefs.quietHoursEnd);
    if (startMin == null || endMin == null) return false;
    final t = now ?? DateTime.now();
    final cur = t.hour * 60 + t.minute;
    if (startMin <= endMin) {
      return cur >= startMin && cur < endMin;
    }
    return cur >= startMin || cur < endMin;
  }

  static int? _parseMinutes(String? hhmm) {
    if (hhmm == null || hhmm.isEmpty) return null;
    final parts = hhmm.split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return h * 60 + m;
  }
}

final localNotificationServiceProvider = Provider<LocalNotificationService>(
  (_) => LocalNotificationService(),
);
