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
    this.triageTag,
    this.assignedHospitalId,
    this.assignedAmbulanceId,
    this.assignedDoctorId,
    this.etaToSceneMinutes,
    this.etaToHospitalMinutes,
  });

  final String id;
  final String emergencyType;
  final String status;
  final String priority;
  final double? latitude;
  final double? longitude;
  final DateTime? createdAt;
  final String? triageTag;
  final String? assignedHospitalId;
  final String? assignedAmbulanceId;
  final String? assignedDoctorId;
  final int? etaToSceneMinutes;
  final int? etaToHospitalMinutes;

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
      triageTag: json['triageTag'] as String?,
      assignedHospitalId: json['assignedHospitalId']?.toString(),
      assignedAmbulanceId: json['assignedAmbulanceId']?.toString(),
      assignedDoctorId: json['assignedDoctorId']?.toString(),
      etaToSceneMinutes: (json['etaToSceneMinutes'] as num?)?.toInt(),
      etaToHospitalMinutes: (json['etaToHospitalMinutes'] as num?)?.toInt(),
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

  Future<EmsIncident> assignAmbulance(
    String incidentId, {
    required String ambulanceId,
    int? etaMinutes,
  }) async {
    try {
      final res = await _api.post<Map<String, dynamic>>(
        '/api/ems/incidents/$incidentId/assign-ambulance',
        data: {
          'ambulanceId': ambulanceId,
          'etaMinutes': ?etaMinutes,
        },
      );
      final incMap = res.data?['incident'] as Map<String, dynamic>?;
      return EmsIncident.fromJson(incMap ?? res.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<EmsIncident> assignDoctor(
    String incidentId, {
    required String doctorUserId,
    String? notes,
  }) async {
    try {
      final res = await _api.post<Map<String, dynamic>>(
        '/api/ems/incidents/$incidentId/assign-doctor',
        data: {
          'doctorUserId': doctorUserId,
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        },
      );
      final incMap = res.data?['incident'] as Map<String, dynamic>?;
      return EmsIncident.fromJson(incMap ?? res.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<void> updateIncidentStatus(
    String incidentId, {
    required String status,
    String? reason,
  }) async {
    try {
      await _api.patch<Map<String, dynamic>>(
        '/api/incidents/$incidentId/status',
        data: {
          'status': status,
          if (reason != null && reason.trim().isNotEmpty)
            'reason': reason.trim(),
        },
      );
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<Map<String, dynamic>> createHandover({
    required String incidentId,
    required String receivingHospitalId,
    String? triageSummary,
    String? vitalSigns,
    String? interventionsAdministered,
    String? allergyAlerts,
    String? medicationNotes,
  }) async {
    try {
      final res = await _api.post<Map<String, dynamic>>(
        '/api/handovers',
        data: {
          'incidentId': incidentId,
          'receivingHospitalId': receivingHospitalId,
          if (triageSummary != null && triageSummary.trim().isNotEmpty)
            'triageSummary': triageSummary.trim(),
          if (vitalSigns != null && vitalSigns.trim().isNotEmpty)
            'vitalSigns': vitalSigns.trim(),
          if (interventionsAdministered != null &&
              interventionsAdministered.trim().isNotEmpty)
            'interventionsAdministered': interventionsAdministered.trim(),
          if (allergyAlerts != null && allergyAlerts.trim().isNotEmpty)
            'allergyAlerts': allergyAlerts.trim(),
          if (medicationNotes != null && medicationNotes.trim().isNotEmpty)
            'medicationNotes': medicationNotes.trim(),
        },
      );
      return Map<String, dynamic>.from(res.data ?? const {});
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<List<Map<String, dynamic>>> listAmbulances() async {
    try {
      final res = await _api.get<List<dynamic>>('/api/ambulances');
      return (res.data ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<List<Map<String, dynamic>>> listDoctors() async {
    try {
      final res = await _api.get<List<dynamic>>(
        '/api/medical-providers?type=DOCTOR',
      );
      return (res.data ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<List<Map<String, dynamic>>> listHospitals() async {
    try {
      final res = await _api.get<List<dynamic>>('/api/hospitals');
      return (res.data ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }
}
