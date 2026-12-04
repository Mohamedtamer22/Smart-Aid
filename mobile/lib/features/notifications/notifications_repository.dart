import 'package:dio/dio.dart';
import '../../core/network/api_client.dart';

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.read,
    required this.createdAt,
    this.title,
    this.body,
    this.category,
    this.priority,
    this.entityType,
    this.entityId,
    this.actionRoute,
    this.payload,
    this.eventKey,
  });

  final String id;
  final String type;
  final bool read;
  final DateTime createdAt;
  final String? title;
  final String? body;
  final String? category;
  final String? priority;
  final String? entityType;
  final String? entityId;
  final String? actionRoute;
  final Map<String, dynamic>? payload;
  final String? eventKey;

  AppNotification copyWith({
    String? id,
    String? type,
    bool? read,
    DateTime? createdAt,
    String? title,
    String? body,
    String? category,
    String? priority,
    String? entityType,
    String? entityId,
    String? actionRoute,
    Map<String, dynamic>? payload,
    String? eventKey,
  }) => AppNotification(
    id: id ?? this.id,
    type: type ?? this.type,
    read: read ?? this.read,
    createdAt: createdAt ?? this.createdAt,
    title: title ?? this.title,
    body: body ?? this.body,
    category: category ?? this.category,
    priority: priority ?? this.priority,
    entityType: entityType ?? this.entityType,
    entityId: entityId ?? this.entityId,
    actionRoute: actionRoute ?? this.actionRoute,
    payload: payload ?? this.payload,
    eventKey: eventKey ?? this.eventKey,
  );

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final rawPayload = json['payload'];
    return AppNotification(
      id: (json['id'] ?? json['notificationId'] ?? '').toString(),
      type:
          (json['type'] ?? json['notificationType'] ?? 'SYSTEM').toString(),
      read: json['read'] as bool? ?? false,
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      title: json['title'] as String?,
      body: json['body'] as String?,
      category: json['category'] as String?,
      priority: json['priority'] as String?,
      entityType: json['entityType'] as String?,
      entityId: json['entityId']?.toString(),
      actionRoute: json['actionRoute'] as String?,
      payload: rawPayload is Map
          ? Map<String, dynamic>.from(rawPayload)
          : null,
      eventKey: json['eventKey'] as String?,
    );
  }
}

class NotificationPreferences {
  const NotificationPreferences({
    this.pushEnabled = true,
    this.emergencySoundEnabled = true,
    this.emergencyVibrationEnabled = true,
    this.quietHoursEnabled = false,
    this.quietHoursStart,
    this.quietHoursEnd,
    this.bloodDonationAlertsEnabled = true,
    this.pharmacyAlertsEnabled = true,
    this.labAlertsEnabled = true,
  });

  final bool pushEnabled;
  final bool emergencySoundEnabled;
  final bool emergencyVibrationEnabled;
  final bool quietHoursEnabled;
  final String? quietHoursStart;
  final String? quietHoursEnd;
  final bool bloodDonationAlertsEnabled;
  final bool pharmacyAlertsEnabled;
  final bool labAlertsEnabled;

  NotificationPreferences copyWith({
    bool? pushEnabled,
    bool? emergencySoundEnabled,
    bool? emergencyVibrationEnabled,
    bool? quietHoursEnabled,
    String? quietHoursStart,
    String? quietHoursEnd,
    bool? bloodDonationAlertsEnabled,
    bool? pharmacyAlertsEnabled,
    bool? labAlertsEnabled,
  }) => NotificationPreferences(
    pushEnabled: pushEnabled ?? this.pushEnabled,
    emergencySoundEnabled:
        emergencySoundEnabled ?? this.emergencySoundEnabled,
    emergencyVibrationEnabled:
        emergencyVibrationEnabled ?? this.emergencyVibrationEnabled,
    quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
    quietHoursStart: quietHoursStart ?? this.quietHoursStart,
    quietHoursEnd: quietHoursEnd ?? this.quietHoursEnd,
    bloodDonationAlertsEnabled:
        bloodDonationAlertsEnabled ?? this.bloodDonationAlertsEnabled,
    pharmacyAlertsEnabled:
        pharmacyAlertsEnabled ?? this.pharmacyAlertsEnabled,
    labAlertsEnabled: labAlertsEnabled ?? this.labAlertsEnabled,
  );

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) =>
      NotificationPreferences(
        pushEnabled: json['pushEnabled'] as bool? ?? true,
        emergencySoundEnabled:
            json['emergencySoundEnabled'] as bool? ?? true,
        emergencyVibrationEnabled:
            json['emergencyVibrationEnabled'] as bool? ?? true,
        quietHoursEnabled: json['quietHoursEnabled'] as bool? ?? false,
        quietHoursStart: json['quietHoursStart']?.toString(),
        quietHoursEnd: json['quietHoursEnd']?.toString(),
        bloodDonationAlertsEnabled:
            json['bloodDonationAlertsEnabled'] as bool? ?? true,
        pharmacyAlertsEnabled:
            json['pharmacyAlertsEnabled'] as bool? ?? true,
        labAlertsEnabled: json['labAlertsEnabled'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() => {
    'pushEnabled': pushEnabled,
    'emergencySoundEnabled': emergencySoundEnabled,
    'emergencyVibrationEnabled': emergencyVibrationEnabled,
    'quietHoursEnabled': quietHoursEnabled,
    'quietHoursStart': quietHoursStart ?? '22:00:00',
    'quietHoursEnd': quietHoursEnd ?? '07:00:00',
    'bloodDonationAlertsEnabled': bloodDonationAlertsEnabled,
    'pharmacyAlertsEnabled': pharmacyAlertsEnabled,
    'labAlertsEnabled': labAlertsEnabled,
  };
}

class NotificationsRepository {
  NotificationsRepository(this._api);
  final ApiClient _api;

  Future<List<AppNotification>> all({
    bool unreadOnly = false,
    String? category,
  }) async {
    try {
      final params = <String, String>{};
      if (unreadOnly) params['unreadOnly'] = 'true';
      if (category != null && category.isNotEmpty) {
        params['category'] = category;
      }
      final path = params.isEmpty
          ? '/api/notifications'
          : Uri(path: '/api/notifications', queryParameters: params).toString();
      final r = await _api.get<List<dynamic>>(path);
      return (r.data ?? const [])
          .cast<Map<String, dynamic>>()
          .map(AppNotification.fromJson)
          .toList();
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<int> unreadCount() async {
    try {
      final r = await _api.get<Map<String, dynamic>>(
        '/api/notifications/unread-count',
      );
      return (r.data?['unreadCount'] as num?)?.toInt() ?? 0;
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<void> markRead(String id) async {
    try {
      await _api.patch<Map<String, dynamic>>('/api/notifications/$id/read');
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<int> markAllRead() async {
    try {
      final r = await _api.post<Map<String, dynamic>>(
        '/api/notifications/read-all',
      );
      return (r.data?['updatedCount'] as num?)?.toInt() ?? 0;
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<NotificationPreferences> getPreferences() async {
    try {
      final r = await _api.get<Map<String, dynamic>>(
        '/api/notifications/preferences',
      );
      return NotificationPreferences.fromJson(r.data ?? const {});
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<NotificationPreferences> updatePreferences(
    NotificationPreferences prefs,
  ) async {
    try {
      final r = await _api.put<Map<String, dynamic>>(
        '/api/notifications/preferences',
        data: prefs.toJson(),
      );
      return NotificationPreferences.fromJson(r.data ?? prefs.toJson());
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<void> registerPushToken({
    required String platform,
    required String fcmToken,
    String? deviceId,
    String? appVersion,
  }) async {
    try {
      await _api.post<Map<String, dynamic>>(
        '/api/notifications/push-tokens',
        data: {
          'platform': platform,
          'fcmToken': fcmToken,
          if (deviceId != null) 'deviceId': deviceId,
          if (appVersion != null) 'appVersion': appVersion,
        },
      );
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<void> unregisterPushToken(String token) async {
    try {
      await _api.delete<void>(
        '/api/notifications/push-tokens/${Uri.encodeComponent(token)}',
      );
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }
}
