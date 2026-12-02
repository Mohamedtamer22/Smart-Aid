import 'package:dio/dio.dart';
import '../../core/network/api_client.dart';

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.read,
    required this.createdAt,
  });
  final String id;
  final String type;
  final bool read;
  final DateTime createdAt;
  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: json['id'] as String,
        type: json['type'] as String,
        read: json['read'] as bool,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}

class NotificationsRepository {
  NotificationsRepository(this._api);
  final ApiClient _api;

  Future<List<AppNotification>> all() async {
    try {
      final r = await _api.get<List<dynamic>>('/api/notifications');
      return (r.data ?? const [])
          .cast<Map<String, dynamic>>()
          .map(AppNotification.fromJson)
          .toList();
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
}
