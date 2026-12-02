import 'package:dio/dio.dart';
import '../../core/network/api_client.dart';

class DisasterStatus {
  const DisasterStatus({
    required this.active,
    this.disasterType,
    this.disasterLevel,
    this.affectedArea,
    this.activatedAt,
    required this.activeIncidentsCount,
    required this.respondersMobilizedCount,
  });

  final bool active;
  final String? disasterType;
  final String? disasterLevel;
  final String? affectedArea;
  final DateTime? activatedAt;
  final int activeIncidentsCount;
  final int respondersMobilizedCount;

  factory DisasterStatus.fromJson(Map<String, dynamic> json) => DisasterStatus(
    active: json['active'] as bool? ?? false,
    disasterType: json['disasterType'] as String?,
    disasterLevel: json['disasterLevel'] as String?,
    affectedArea: json['affectedArea'] as String?,
    activatedAt: json['activatedAt'] == null
        ? null
        : DateTime.parse(json['activatedAt'] as String),
    activeIncidentsCount: json['activeIncidentsCount'] as int? ?? 0,
    respondersMobilizedCount: json['respondersMobilizedCount'] as int? ?? 0,
  );
}

class MassCasualtyIncident {
  const MassCasualtyIncident({
    required this.id,
    required this.emergencyType,
    required this.status,
    required this.priority,
    required this.triageTag,
    required this.latitude,
    required this.longitude,
    required this.notes,
    required this.createdAt,
    required this.assignedRespondersCount,
  });

  final String id;
  final String emergencyType;
  final String status;
  final String priority;
  final String triageTag;
  final double latitude;
  final double longitude;
  final String notes;
  final DateTime createdAt;
  final int assignedRespondersCount;

  factory MassCasualtyIncident.fromJson(Map<String, dynamic> json) =>
      MassCasualtyIncident(
        id: json['id'] as String,
        emergencyType: json['emergencyType'] as String? ?? 'UNKNOWN',
        status: json['status'] as String? ?? 'NEW',
        priority: json['priority'] as String? ?? 'STANDARD',
        triageTag: json['triageTag'] as String? ?? 'YELLOW',
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        notes: json['notes'] as String? ?? '',
        createdAt: DateTime.parse(json['createdAt'] as String),
        assignedRespondersCount: json['assignedRespondersCount'] as int? ?? 0,
      );
}

class DisasterOverview {
  const DisasterOverview({
    required this.status,
    required this.priorityQueue,
    required this.redCount,
    required this.yellowCount,
    required this.greenCount,
    required this.blackCount,
  });

  final DisasterStatus status;
  final List<MassCasualtyIncident> priorityQueue;
  final int redCount;
  final int yellowCount;
  final int greenCount;
  final int blackCount;

  factory DisasterOverview.fromJson(Map<String, dynamic> json) =>
      DisasterOverview(
        status: DisasterStatus.fromJson(json['status'] as Map<String, dynamic>),
        priorityQueue: (json['priorityQueue'] as List<dynamic>)
            .map(
              (e) => MassCasualtyIncident.fromJson(e as Map<String, dynamic>),
            )
            .toList(),
        redCount: json['redCount'] as int? ?? 0,
        yellowCount: json['yellowCount'] as int? ?? 0,
        greenCount: json['greenCount'] as int? ?? 0,
        blackCount: json['blackCount'] as int? ?? 0,
      );
}

class DisasterRepository {
  DisasterRepository(this._api);
  final ApiClient _api;

  Future<DisasterStatus> getStatus() async {
    try {
      final response = await _api.get<Map<String, dynamic>>(
        '/api/disaster/status',
      );
      return DisasterStatus.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<DisasterOverview> getOverview() async {
    try {
      final response = await _api.get<Map<String, dynamic>>(
        '/api/disaster/overview',
      );
      return DisasterOverview.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<DisasterStatus> activate({
    required String disasterType,
    required String disasterLevel,
    required String affectedArea,
    String? notes,
  }) async {
    try {
      final response = await _api.post<Map<String, dynamic>>(
        '/api/disaster/activate',
        data: {
          'disasterType': disasterType,
          'disasterLevel': disasterLevel,
          'affectedArea': affectedArea,
          'notes': notes,
        },
      );
      return DisasterStatus.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<DisasterStatus> deactivate() async {
    try {
      final response = await _api.post<Map<String, dynamic>>(
        '/api/disaster/deactivate',
      );
      return DisasterStatus.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<void> updateTriageTag(
    String incidentId,
    String triageTag, {
    String? notes,
  }) async {
    try {
      await _api.patch<dynamic>(
        '/api/disaster/incidents/$incidentId/triage',
        data: {'triageTag': triageTag, 'notes': notes},
      );
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }
}
