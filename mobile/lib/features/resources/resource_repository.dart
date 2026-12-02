import 'package:dio/dio.dart';
import '../../core/network/api_client.dart';

class HospitalResource {
  const HospitalResource({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.updatedAt,
    this.estimatedCongestion,
    this.verified = true,
    this.specialties = const [],
    this.resources = const [],
    this.sandboxData = false,
  });

  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final DateTime? updatedAt;
  final int? estimatedCongestion;
  final bool verified;
  final List<String> specialties;
  final List<String> resources;
  final bool sandboxData;

  factory HospitalResource.fromJson(Map<String, dynamic> json) =>
      HospitalResource(
        id: json['id'] as String,
        name: json['name'] as String,
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        updatedAt: json['updatedAt'] == null
            ? null
            : DateTime.tryParse(json['updatedAt'].toString()),
        estimatedCongestion: (json['estimatedCongestion'] as num?)?.toInt(),
        verified: json['verified'] as bool? ?? true,
        specialties:
            (json['specialties'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        resources:
            (json['resources'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        sandboxData: json['sandboxData'] as bool? ?? false,
      );
}

class AedResource {
  const AedResource({
    required this.id,
    required this.label,
    required this.resourceType,
    required this.latitude,
    required this.longitude,
    required this.availabilityStatus,
    required this.verified,
    this.distanceMeters,
    this.updatedAt,
  });

  final String id;
  final String label;
  final String resourceType;
  final double latitude;
  final double longitude;
  final String availabilityStatus;
  final bool verified;
  final double? distanceMeters;
  final DateTime? updatedAt;

  factory AedResource.fromJson(Map<String, dynamic> json) => AedResource(
    id: json['id'] as String,
    label: json['label'] as String,
    resourceType: json['resourceType'] as String? ?? 'AED',
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    availabilityStatus: json['availabilityStatus'] as String? ?? 'AVAILABLE',
    verified: json['verified'] as bool? ?? true,
    distanceMeters: (json['distanceMeters'] as num?)?.toDouble(),
    updatedAt: json['updatedAt'] == null
        ? null
        : DateTime.tryParse(json['updatedAt'].toString()),
  );
}

class AmbulanceResource {
  const AmbulanceResource({
    required this.id,
    required this.callSign,
    required this.status,
    this.latitude,
    this.longitude,
    this.updatedAt,
  });

  final String id;
  final String callSign;
  final String status;
  final double? latitude;
  final double? longitude;
  final DateTime? updatedAt;

  factory AmbulanceResource.fromJson(Map<String, dynamic> json) =>
      AmbulanceResource(
        id: json['id'] as String,
        callSign: json['callSign'] as String,
        status: json['status'] as String? ?? 'AVAILABLE',
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        updatedAt: json['updatedAt'] == null
            ? null
            : DateTime.tryParse(json['updatedAt'].toString()),
      );
}

class ResourceRepository {
  ResourceRepository(this._api);

  final ApiClient _api;

  Future<List<HospitalResource>> verifiedHospitals() async {
    try {
      final response = await _api.get<List<dynamic>>('/api/hospitals');
      return response.data!
          .cast<Map<String, dynamic>>()
          .map(HospitalResource.fromJson)
          .toList();
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<List<AedResource>> verifiedAeds() async {
    try {
      final response = await _api.get<List<dynamic>>('/api/aed-devices');
      return response.data!
          .cast<Map<String, dynamic>>()
          .map(AedResource.fromJson)
          .toList();
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<List<AmbulanceResource>> ambulances() async {
    try {
      final response = await _api.get<List<dynamic>>('/api/ambulances');
      return response.data!
          .cast<Map<String, dynamic>>()
          .map(AmbulanceResource.fromJson)
          .toList();
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }
}
