import 'package:dio/dio.dart';
import '../../core/network/api_client.dart';

class EmergencyIncident {
  const EmergencyIncident({
    required this.id,
    required this.emergencyType,
    required this.status,
    required this.priority,
    required this.latitude,
    required this.longitude,
    required this.createdAt,
    this.notes,
    this.source,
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
  final double latitude;
  final double longitude;
  final DateTime createdAt;
  final String? notes;
  final String? source;
  final String? triageTag;
  final String? assignedHospitalId;
  final String? assignedAmbulanceId;
  final String? assignedDoctorId;
  final int? etaToSceneMinutes;
  final int? etaToHospitalMinutes;

  factory EmergencyIncident.fromJson(Map<String, dynamic> json) {
    final location = json['location'] as Map<String, dynamic>;
    return EmergencyIncident(
      id: json['id'] as String,
      emergencyType: json['emergencyType'] as String,
      status: json['status'] as String,
      priority: json['priority'] as String,
      latitude: (location['latitude'] as num).toDouble(),
      longitude: (location['longitude'] as num).toDouble(),
      createdAt: DateTime.parse(json['createdAt'] as String),
      notes: json['notes'] as String?,
      source: json['source'] as String?,
      triageTag: json['triageTag'] as String?,
      assignedHospitalId: json['assignedHospitalId']?.toString(),
      assignedAmbulanceId: json['assignedAmbulanceId']?.toString(),
      assignedDoctorId: json['assignedDoctorId']?.toString(),
      etaToSceneMinutes: (json['etaToSceneMinutes'] as num?)?.toInt(),
      etaToHospitalMinutes: (json['etaToHospitalMinutes'] as num?)?.toInt(),
    );
  }
}

class EmergencyTriage {
  const EmergencyTriage({
    this.conscious,
    this.breathing,
    this.severeBleeding,
    this.chestPain,
    this.fallOccurred,
    this.trafficAccident,
    this.selectedEmergencyType,
    this.notes,
  });

  final bool? conscious;
  final bool? breathing;
  final bool? severeBleeding;
  final bool? chestPain;
  final bool? fallOccurred;
  final bool? trafficAccident;
  final String? selectedEmergencyType;
  final String? notes;

  Map<String, bool?> toJson() => {
    'conscious': conscious,
    'breathing': breathing,
    'severeBleeding': severeBleeding,
    'chestPain': chestPain,
    'fallOccurred': fallOccurred,
    'trafficAccident': trafficAccident,
  };
}

class IncidentTimelineEvent {
  const IncidentTimelineEvent({
    required this.status,
    required this.reason,
    required this.occurredAt,
  });
  final String status;
  final String? reason;
  final DateTime occurredAt;
  factory IncidentTimelineEvent.fromJson(Map<String, dynamic> json) =>
      IncidentTimelineEvent(
        status: json['status'] as String,
        reason: json['reason'] as String?,
        occurredAt: DateTime.parse(json['occurredAt'] as String),
      );
}

class EmergencyResponder {
  const EmergencyResponder({
    required this.volunteerId,
    required this.volunteerName,
    required this.taskType,
    required this.responseStatus,
    required this.etaMinutes,
    this.taskNotes,
    this.assignedAt,
    this.updatedAt,
    this.latitude,
    this.longitude,
  });

  final String volunteerId;
  final String volunteerName;
  final String taskType;
  final String responseStatus;
  final int etaMinutes;
  final String? taskNotes;
  final DateTime? assignedAt;
  final DateTime? updatedAt;
  final double? latitude;
  final double? longitude;

  String get displayName => volunteerName;
  String get status => responseStatus;
  bool get hasCoordinates => latitude != null && longitude != null;

  factory EmergencyResponder.fromJson(Map<String, dynamic> json) =>
      EmergencyResponder(
        volunteerId:
            json['volunteerId'] as String? ?? json['id'] as String? ?? '',
        volunteerName:
            json['displayName'] as String? ??
            json['volunteerName'] as String? ??
            json['name'] as String? ??
            'Field Volunteer',
        taskType: json['taskType'] as String? ?? 'PRIMARY_RESPONSE',
        responseStatus:
            json['status'] as String? ??
            json['responseStatus'] as String? ??
            'ACCEPTED',
        etaMinutes: (json['etaMinutes'] as num?)?.toInt() ?? 5,
        taskNotes: json['taskNotes'] as String?,
        assignedAt: json['assignedAt'] == null
            ? null
            : DateTime.tryParse(json['assignedAt'].toString()),
        updatedAt: json['updatedAt'] == null
            ? null
            : DateTime.tryParse(json['updatedAt'].toString()),
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
      );

  Map<String, dynamic> toJson() => {
    'volunteerId': volunteerId,
    'displayName': volunteerName,
    'volunteerName': volunteerName,
    'taskType': taskType,
    'status': responseStatus,
    'responseStatus': responseStatus,
    'etaMinutes': etaMinutes,
    if (taskNotes != null) 'taskNotes': taskNotes,
    if (assignedAt != null) 'assignedAt': assignedAt!.toIso8601String(),
    if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
    if (latitude != null) 'latitude': latitude,
    if (longitude != null) 'longitude': longitude,
  };
}

class EmergencyIncidentDetail {
  const EmergencyIncidentDetail({
    required this.incident,
    required this.timeline,
    this.responders = const [],
  });
  final EmergencyIncident incident;
  final List<IncidentTimelineEvent> timeline;
  final List<EmergencyResponder> responders;

  factory EmergencyIncidentDetail.fromJson(Map<String, dynamic> json) =>
      EmergencyIncidentDetail(
        incident: EmergencyIncident.fromJson(
          json['incident'] as Map<String, dynamic>,
        ),
        timeline:
            (json['timeline'] as List<dynamic>?)
                ?.cast<Map<String, dynamic>>()
                .map(IncidentTimelineEvent.fromJson)
                .toList() ??
            const [],
        responders:
            (json['responders'] as List<dynamic>?)
                ?.map(
                  (e) => EmergencyResponder.fromJson(
                    Map<String, dynamic>.from(e as Map),
                  ),
                )
                .toList() ??
            const [],
      );

  Map<String, dynamic> toJson() => {
    'incident': {
      'id': incident.id,
      'emergencyType': incident.emergencyType,
      'status': incident.status,
      'priority': incident.priority,
      'location': {
        'latitude': incident.latitude,
        'longitude': incident.longitude,
      },
      'createdAt': incident.createdAt.toIso8601String(),
      if (incident.notes != null) 'notes': incident.notes,
      if (incident.triageTag != null) 'triageTag': incident.triageTag,
      if (incident.assignedHospitalId != null)
        'assignedHospitalId': incident.assignedHospitalId,
      if (incident.assignedAmbulanceId != null)
        'assignedAmbulanceId': incident.assignedAmbulanceId,
      if (incident.assignedDoctorId != null)
        'assignedDoctorId': incident.assignedDoctorId,
      if (incident.etaToSceneMinutes != null)
        'etaToSceneMinutes': incident.etaToSceneMinutes,
      if (incident.etaToHospitalMinutes != null)
        'etaToHospitalMinutes': incident.etaToHospitalMinutes,
    },
    'timeline': timeline
        .map(
          (e) => {
            'status': e.status,
            'reason': e.reason,
            'occurredAt': e.occurredAt.toIso8601String(),
          },
        )
        .toList(),
    'responders': responders.map((r) => r.toJson()).toList(),
  };
}

class EmergencyRepository {
  EmergencyRepository(this._api);
  final ApiClient _api;

  Future<EmergencyIncident> createManual(
    double latitude,
    double longitude, {
    EmergencyTriage? triage,
    String emergencyType = 'MEDICAL',
    String? notes,
    required String idempotencyKey,
  }) async {
    try {
      final cleanNotes = notes?.trim();
      final response = await _api.post<Map<String, dynamic>>(
        '/api/incidents',
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
        data: {
          'emergencyType': emergencyType,
          'location': {'latitude': latitude, 'longitude': longitude},
          if (cleanNotes != null && cleanNotes.isNotEmpty) 'notes': cleanNotes,
          'triage': triage?.toJson() ?? <String, bool?>{},
        },
      );
      return EmergencyIncident.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<List<EmergencyIncident>> mine() async {
    try {
      final response = await _api.get<List<dynamic>>('/api/incidents/mine');
      return response.data!
          .cast<Map<String, dynamic>>()
          .map(EmergencyIncident.fromJson)
          .toList();
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<EmergencyIncidentDetail> detail(String id) async {
    try {
      final response = await _api.get<Map<String, dynamic>>(
        '/api/incidents/$id',
      );
      return EmergencyIncidentDetail.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<EmergencyIncident> cancel(String id) async {
    try {
      final response = await _api.patch<Map<String, dynamic>>(
        '/api/incidents/$id/status',
        data: {'status': 'CANCELLED', 'reason': 'Cancelled by reporter'},
      );
      return EmergencyIncident.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }
}
