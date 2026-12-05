import 'package:dio/dio.dart';
import '../../core/network/api_client.dart';

class MedicalProfileData {
  const MedicalProfileData({
    this.bloodType,
    this.allergies,
    this.medications,
    this.emergencyNotes,
    required this.sharingConsent,
  });
  final String? bloodType;
  final String? allergies;
  final String? medications;
  final String? emergencyNotes;
  final bool sharingConsent;
  factory MedicalProfileData.fromJson(Map<String, dynamic> json) =>
      MedicalProfileData(
        bloodType: json['bloodType'] as String?,
        allergies: json['allergies'] as String?,
        medications: json['medications'] as String?,
        emergencyNotes: json['emergencyNotes'] as String?,
        sharingConsent: json['sharingConsent'] as bool? ?? false,
      );
  Map<String, dynamic> toJson() => {
    'bloodType': bloodType,
    'allergies': allergies,
    'medications': medications,
    'emergencyNotes': emergencyNotes,
    'sharingConsent': sharingConsent,
  };
}

class EmergencyContactData {
  const EmergencyContactData({
    required this.id,
    required this.fullName,
    this.relationship,
    required this.phone,
    required this.primary,
  });
  final String id;
  final String fullName;
  final String? relationship;
  final String phone;
  final bool primary;
  factory EmergencyContactData.fromJson(Map<String, dynamic> json) =>
      EmergencyContactData(
        id: json['id'] as String,
        fullName: json['fullName'] as String,
        relationship: json['relationship'] as String?,
        phone: json['phone'] as String,
        primary: json['primary'] as bool,
      );
  Map<String, dynamic> toJson() => {
    'fullName': fullName,
    'relationship': relationship,
    'phone': phone,
    'primary': primary,
  };
}

class ProfileRepository {
  ProfileRepository(this._api);
  final ApiClient _api;

  Future<MedicalProfileData> medicalProfile() async {
    try {
      final r = await _api.get<Map<String, dynamic>>('/api/medical-profile');
      return MedicalProfileData.fromJson(r.data!);
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<MedicalProfileData> saveMedicalProfile(
    MedicalProfileData value,
  ) async {
    try {
      final r = await _api.put<Map<String, dynamic>>(
        '/api/medical-profile',
        data: value.toJson(),
      );
      return MedicalProfileData.fromJson(r.data!);
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<List<EmergencyContactData>> contacts() async {
    try {
      final r = await _api.get<List<dynamic>>('/api/emergency-contacts');
      return (r.data ?? const [])
          .cast<Map<String, dynamic>>()
          .map(EmergencyContactData.fromJson)
          .toList();
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<EmergencyContactData> saveContact(EmergencyContactData value) async {
    try {
      final r = value.id.isEmpty
          ? await _api.post<Map<String, dynamic>>(
              '/api/emergency-contacts',
              data: value.toJson(),
            )
          : await _api.put<Map<String, dynamic>>(
              '/api/emergency-contacts/${value.id}',
              data: value.toJson(),
            );
      return EmergencyContactData.fromJson(r.data!);
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<void> deleteContact(String id) async {
    try {
      await _api.delete<void>('/api/emergency-contacts/$id');
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }
}
