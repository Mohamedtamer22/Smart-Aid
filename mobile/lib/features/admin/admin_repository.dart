import 'package:dio/dio.dart';
import '../../core/network/api_client.dart';

class SystemOverview {
  const SystemOverview({
    required this.totalUsers,
    required this.totalVolunteers,
    required this.pendingVolunteerVerifications,
    required this.activeIncidents,
    required this.totalHospitals,
    required this.totalAmbulances,
    required this.totalAeds,
  });

  final int totalUsers;
  final int totalVolunteers;
  final int pendingVolunteerVerifications;
  final int activeIncidents;
  final int totalHospitals;
  final int totalAmbulances;
  final int totalAeds;

  factory SystemOverview.fromJson(Map<String, dynamic> json) => SystemOverview(
    totalUsers: json['totalUsers'] as int? ?? 0,
    totalVolunteers: json['totalVolunteers'] as int? ?? 0,
    pendingVolunteerVerifications:
        json['pendingVolunteerVerifications'] as int? ?? 0,
    activeIncidents: json['activeIncidents'] as int? ?? 0,
    totalHospitals: json['totalHospitals'] as int? ?? 0,
    totalAmbulances: json['totalAmbulances'] as int? ?? 0,
    totalAeds: json['totalAeds'] as int? ?? 0,
  );
}

class UserSummary {
  const UserSummary({
    required this.id,
    required this.email,
    required this.displayName,
    required this.enabled,
    required this.roles,
    required this.createdAt,
  });

  final String id;
  final String email;
  final String displayName;
  final bool enabled;
  final List<String> roles;
  final DateTime createdAt;

  factory UserSummary.fromJson(Map<String, dynamic> json) => UserSummary(
    id: json['id'] as String,
    email: json['email'] as String,
    displayName: json['displayName'] as String? ?? '',
    enabled: json['enabled'] as bool? ?? true,
    roles: (json['roles'] as List<dynamic>? ?? []).cast<String>(),
    createdAt: DateTime.parse(json['createdAt'] as String),
  );
}

class VolunteerSummary {
  const VolunteerSummary({
    required this.userId,
    required this.email,
    required this.displayName,
    required this.verified,
    required this.available,
    this.latitude,
    this.longitude,
    required this.updatedAt,
  });

  final String userId;
  final String email;
  final String displayName;
  final bool verified;
  final bool available;
  final double? latitude;
  final double? longitude;
  final DateTime updatedAt;

  factory VolunteerSummary.fromJson(Map<String, dynamic> json) =>
      VolunteerSummary(
        userId: json['userId'] as String,
        email: json['email'] as String,
        displayName: json['displayName'] as String? ?? '',
        verified: json['verified'] as bool? ?? false,
        available: json['available'] as bool? ?? false,
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );
}

class AuditLogEntry {
  const AuditLogEntry({
    required this.id,
    this.actorId,
    required this.action,
    required this.entityType,
    this.entityId,
    this.traceId,
    required this.createdAt,
  });

  final String id;
  final String? actorId;
  final String action;
  final String entityType;
  final String? entityId;
  final String? traceId;
  final DateTime createdAt;

  factory AuditLogEntry.fromJson(Map<String, dynamic> json) => AuditLogEntry(
    id: json['id'] as String,
    actorId: json['actorId'] as String?,
    action: json['action'] as String,
    entityType: json['entityType'] as String,
    entityId: json['entityId'] as String?,
    traceId: json['traceId'] as String?,
    createdAt: DateTime.parse(json['createdAt'] as String),
  );
}

class AdminRepository {
  AdminRepository(this._api);
  final ApiClient _api;

  Future<SystemOverview> getOverview() async {
    try {
      final response = await _api.get<Map<String, dynamic>>(
        '/api/admin/overview',
      );
      return SystemOverview.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<List<UserSummary>> listUsers() async {
    try {
      final response = await _api.get<List<dynamic>>('/api/admin/users');
      return (response.data ?? const [])
          .cast<Map<String, dynamic>>()
          .map(UserSummary.fromJson)
          .toList();
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<UserSummary> updateUserRoles(String userId, List<String> roles) async {
    try {
      final response = await _api.patch<Map<String, dynamic>>(
        '/api/admin/users/$userId/roles',
        data: {'roles': roles},
      );
      return UserSummary.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<UserSummary> updateUserStatus(String userId, bool enabled) async {
    try {
      final response = await _api.patch<Map<String, dynamic>>(
        '/api/admin/users/$userId/status',
        data: {'enabled': enabled},
      );
      return UserSummary.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<List<VolunteerSummary>> listVolunteers() async {
    try {
      final response = await _api.get<List<dynamic>>('/api/admin/volunteers');
      return (response.data ?? const [])
          .cast<Map<String, dynamic>>()
          .map(VolunteerSummary.fromJson)
          .toList();
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<void> verifyVolunteer(String userId) async {
    try {
      await _api.post<dynamic>('/api/admin/volunteers/$userId/verify');
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<List<AuditLogEntry>> listAuditLogs() async {
    try {
      final response = await _api.get<List<dynamic>>('/api/admin/audit-logs');
      return (response.data ?? const [])
          .cast<Map<String, dynamic>>()
          .map(AuditLogEntry.fromJson)
          .toList();
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }
}
