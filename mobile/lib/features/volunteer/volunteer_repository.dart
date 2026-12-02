import 'package:dio/dio.dart';
import '../../core/network/api_client.dart';

class VolunteerProfile {
  const VolunteerProfile({
    required this.verified,
    required this.available,
    required this.certificationValid,
    required this.dispatchEligible,
    required this.skills,
    this.latitude,
    this.longitude,
  });
  final bool verified;
  final bool available;
  final bool certificationValid;
  final bool dispatchEligible;
  final List<String> skills;
  final double? latitude;
  final double? longitude;

  factory VolunteerProfile.fromJson(Map<String, dynamic> json) {
    final location = json['location'] as Map<String, dynamic>?;
    return VolunteerProfile(
      verified: json['verified'] == true,
      available: json['available'] == true,
      certificationValid: json['certificationValid'] == true,
      dispatchEligible: json['dispatchEligible'] == true,
      skills:
          (json['skills'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      latitude: location == null
          ? null
          : (location['latitude'] as num?)?.toDouble(),
      longitude: location == null
          ? null
          : (location['longitude'] as num?)?.toDouble(),
    );
  }
}

class VolunteerIncident {
  const VolunteerIncident({
    required this.id,
    required this.emergencyType,
    required this.priority,
    required this.distanceKm,
    required this.etaMinutes,
    required this.latitude,
    required this.longitude,
    required this.matchingSkills,
  });
  final String id;
  final String emergencyType;
  final String priority;
  final double distanceKm;
  final int etaMinutes;
  final double latitude;
  final double longitude;
  final List<String> matchingSkills;

  factory VolunteerIncident.fromJson(Map<String, dynamic> json) {
    final incident = (json['incident'] as Map<String, dynamic>?) ?? const {};
    final location =
        (incident['location'] as Map<String, dynamic>?) ?? const {};
    return VolunteerIncident(
      id: (incident['id'] as String?) ?? '',
      emergencyType: (incident['emergencyType'] as String?) ?? '',
      priority: (incident['priority'] as String?) ?? '',
      distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0.0,
      etaMinutes: (json['estimatedEtaMinutes'] as num?)?.toInt() ?? 0,
      latitude: (location['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (location['longitude'] as num?)?.toDouble() ?? 0.0,
      matchingSkills:
          (json['matchingSkills'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }
}

class VolunteerMission {
  const VolunteerMission({
    required this.id,
    required this.status,
    required this.etaMinutes,
    required this.incident,
  });
  final String id;
  final String status;
  final int etaMinutes;
  final VolunteerIncident incident;

  factory VolunteerMission.fromJson(Map<String, dynamic> json) {
    final incident = (json['incident'] as Map<String, dynamic>?) ?? const {};
    final location =
        (incident['location'] as Map<String, dynamic>?) ?? const {};
    final eta = (json['estimatedEtaMinutes'] as num?)?.toInt() ?? 0;
    return VolunteerMission(
      id: (json['id'] as String?) ?? '',
      status: (json['status'] as String?) ?? '',
      etaMinutes: eta,
      incident: VolunteerIncident(
        id: (incident['id'] as String?) ?? '',
        emergencyType: (incident['emergencyType'] as String?) ?? '',
        priority: (incident['priority'] as String?) ?? '',
        distanceKm: 0,
        etaMinutes: eta,
        latitude: (location['latitude'] as num?)?.toDouble() ?? 0.0,
        longitude: (location['longitude'] as num?)?.toDouble() ?? 0.0,
        matchingSkills: const [],
      ),
    );
  }
}

class VolunteerDashboard {
  const VolunteerDashboard({
    required this.profile,
    required this.nearbyEligibleIncidents,
    this.activeMission,
  });
  final VolunteerProfile profile;
  final int nearbyEligibleIncidents;
  final VolunteerMission? activeMission;

  factory VolunteerDashboard.fromJson(Map<String, dynamic> json) =>
      VolunteerDashboard(
        profile: VolunteerProfile.fromJson(
          (json['profile'] as Map<String, dynamic>?) ?? const {},
        ),
        nearbyEligibleIncidents:
            (json['nearbyEligibleIncidents'] as num?)?.toInt() ?? 0,
        activeMission: json['activeMission'] == null
            ? null
            : VolunteerMission.fromJson(
                json['activeMission'] as Map<String, dynamic>,
              ),
      );
}

class VolunteerRepository {
  VolunteerRepository(this._api);
  final ApiClient _api;

  Future<VolunteerDashboard> dashboard() async {
    try {
      final response = await _api.get<Map<String, dynamic>>(
        '/api/volunteers/dashboard',
      );
      return VolunteerDashboard.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<VolunteerProfile> startOnboarding() async {
    try {
      final response = await _api.post<Map<String, dynamic>>(
        '/api/volunteers/me/onboarding',
      );
      return VolunteerProfile.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<VolunteerProfile> updateAvailability(bool available) =>
      _profilePut('/api/volunteers/me/availability', {'available': available});

  Future<VolunteerProfile> updateLocation(double latitude, double longitude) =>
      _profilePut('/api/volunteers/me/location', {
        'latitude': latitude,
        'longitude': longitude,
      });

  Future<List<VolunteerIncident>> nearbyIncidents() async {
    try {
      final response = await _api.get<List<dynamic>>(
        '/api/volunteers/incidents/nearby',
      );
      return (response.data ?? const [])
          .cast<Map<String, dynamic>>()
          .map(VolunteerIncident.fromJson)
          .toList();
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<VolunteerMission> accept(String incidentId) =>
      _missionPost('/api/volunteers/incidents/$incidentId/accept');

  Future<VolunteerMission> updateMission(String missionId, String status) =>
      _missionPatch('/api/volunteers/missions/$missionId', {'status': status});

  Future<VolunteerProfile> _profilePut(String path, Object data) async {
    try {
      final response = await _api.put<Map<String, dynamic>>(path, data: data);
      return VolunteerProfile.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<VolunteerMission> _missionPost(String path) async {
    try {
      final response = await _api.post<Map<String, dynamic>>(path);
      return VolunteerMission.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<VolunteerMission> _missionPatch(String path, Object data) async {
    try {
      final response = await _api.patch<Map<String, dynamic>>(path, data: data);
      return VolunteerMission.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }
}
