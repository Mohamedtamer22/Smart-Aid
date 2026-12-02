import 'package:dio/dio.dart';
import '../../core/network/api_client.dart';

class EmsIncident {
  const EmsIncident({
    required this.id,
    required this.emergencyType,
    required this.status,
    required this.priority,
    this.latitude,
    this.longitude,
    this.createdAt,
  });

  final String id;
  final String emergencyType;
  final String status;
  final String priority;
  final double? latitude;
  final double? longitude;
  final DateTime? createdAt;

  bool get hasCoordinates => latitude != null && longitude != null;

  factory EmsIncident.fromJson(Map<String, dynamic> json) {
    final location = json['location'] as Map<String, dynamic>?;
    return EmsIncident(
      id: json['id'] as String,
      emergencyType: json['emergencyType'] as String,
      status: json['status'] as String,
      priority: json['priority'] as String,
      latitude: (location?['latitude'] as num?)?.toDouble(),
      longitude: (location?['longitude'] as num?)?.toDouble(),
      createdAt: json['createdAt'] == null
          ? null
          : DateTime.tryParse(json['createdAt'].toString()),
    );
  }
}

class SmartDispatchRecommendation {
  const SmartDispatchRecommendation({
    required this.responderId,
    required this.displayName,
    required this.score,
    required this.etaMinutes,
    this.matchingSkills = const [],
    this.reasons = const [],
  });

  final String responderId;
  final String displayName;
  final double score;
  final int etaMinutes;
  final List<String> matchingSkills;
  final List<String> reasons;

  factory SmartDispatchRecommendation.fromJson(
    Map<String, dynamic> json, {
    String? resolvedName,
  }) {
    final id = json['responderId']?.toString() ?? '';
    final shortId = id.length >= 8 ? id.substring(0, 8) : id;
    return SmartDispatchRecommendation(
      responderId: id,
      displayName:
          resolvedName ??
          (json['displayName'] as String?) ??
          'Responder • $shortId',
      score: (json['score'] as num?)?.toDouble() ?? 0.0,
      etaMinutes: (json['etaMinutes'] as num?)?.toInt() ?? 5,
      matchingSkills:
          (json['matchingSkills'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      reasons:
          (json['reasons'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }
}

class EmsDashboard {
  const EmsDashboard({
    required this.activeIncidents,
    required this.criticalIncidents,
    required this.incidents,
  });
  final int activeIncidents;
  final int criticalIncidents;
  final List<EmsIncident> incidents;

  factory EmsDashboard.fromJson(Map<String, dynamic> json) => EmsDashboard(
    activeIncidents: json['activeIncidents'] as int,
    criticalIncidents: json['criticalIncidents'] as int,
    incidents: (json['incidents'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(EmsIncident.fromJson)
        .toList(),
  );
}

class EmsRepository {
  EmsRepository(this._api);
  final ApiClient _api;

  Future<EmsDashboard> dashboard() async {
    try {
      final response = await _api.get<Map<String, dynamic>>(
        '/api/ems/dashboard',
      );
      return EmsDashboard.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<void> assign(String incidentId) async {
    try {
      await _api.post<Map<String, dynamic>>(
        '/api/ems/incidents/$incidentId/assign',
      );
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<List<SmartDispatchRecommendation>> recommendations(
    String incidentId,
  ) async {
    try {
      final response = await _api.get<List<dynamic>>(
        '/api/smart-dispatch/incidents/$incidentId/recommendations',
      );
      final rawList = (response.data ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      final nameByVolunteerId = <String, String>{};
      if (rawList.isNotEmpty) {
        try {
          final feedUri = Uri(
            path: '/api/map/feed',
            queryParameters: const {
              'includeIncidents': 'false',
              'includeResponders': 'true',
              'includeHospitals': 'false',
              'includeAeds': 'false',
              'includeAmbulances': 'false',
            },
          );
          final feedRes = await _api.get<Map<String, dynamic>>(
            feedUri.toString(),
          );
          final responders =
              feedRes.data?['responders'] as List<dynamic>? ?? const [];
          for (final item in responders) {
            if (item is Map) {
              final id = item['volunteerId']?.toString();
              final name = item['displayName']?.toString();
              if (id != null &&
                  id.isNotEmpty &&
                  name != null &&
                  name.isNotEmpty) {
                nameByVolunteerId[id] = name;
              }
            }
          }
        } catch (_) {
          // Display name enrichment is best-effort.
        }
      }

      return rawList
          .map(
            (json) => SmartDispatchRecommendation.fromJson(
              json,
              resolvedName: nameByVolunteerId[json['responderId']?.toString()],
            ),
          )
          .toList();
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<void> assignResponders(
    String incidentId,
    List<Map<String, String>> responders,
  ) async {
    try {
      await _api.post<Map<String, dynamic>>(
        '/api/ems/incidents/$incidentId/assign-responders',
        data: {'responders': responders},
      );
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }
}
