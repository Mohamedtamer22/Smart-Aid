import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/config/app_config.dart';
import '../../core/network/api_client.dart';
import '../../core/storage/token_store.dart';

class PharmacyItem {
  const PharmacyItem({
    required this.id,
    required this.name,
    required this.address,
    required this.phone,
    required this.openingHours,
    required this.emergencySuppliesAvailable,
    this.ownerUserId,
    this.verified = true,
  });

  final String id;
  final String name;
  final String address;
  final String phone;
  final String openingHours;
  final bool emergencySuppliesAvailable;
  final String? ownerUserId;
  final bool verified;

  factory PharmacyItem.fromJson(Map<String, dynamic> json) => PharmacyItem(
    id: json['id']?.toString() ?? '',
    name: json['name'] as String? ?? 'Pharmacy',
    address: json['address'] as String? ?? '',
    phone: json['phone'] as String? ?? '',
    openingHours: json['openingHours'] as String? ?? '24/7',
    emergencySuppliesAvailable:
        json['emergencySuppliesAvailable'] as bool? ?? true,
    ownerUserId: json['ownerUserId']?.toString(),
    verified: json['verified'] as bool? ?? true,
  );
}

class MedicineItem {
  const MedicineItem({
    required this.id,
    required this.name,
    this.activeIngredient,
    this.dosageForm,
    this.strength,
    this.category,
    this.manufacturer,
    this.emergencySupply = false,
    this.prescriptionRequired = false,
  });

  final String id;
  final String name;
  final String? activeIngredient;
  final String? dosageForm;
  final String? strength;
  final String? category;
  final String? manufacturer;
  final bool emergencySupply;
  final bool prescriptionRequired;

  factory MedicineItem.fromJson(Map<String, dynamic> json) => MedicineItem(
    id: json['id']?.toString() ?? '',
    name: json['name'] as String? ?? 'Medicine',
    activeIngredient: json['activeIngredient'] as String?,
    dosageForm: json['dosageForm'] as String?,
    strength: json['strength'] as String?,
    category: json['category'] as String?,
    manufacturer: json['manufacturer'] as String?,
    emergencySupply: json['emergencySupply'] as bool? ?? false,
    prescriptionRequired: json['prescriptionRequired'] as bool? ?? false,
  );
}

class PharmacyInventoryItem {
  const PharmacyInventoryItem({
    required this.inventoryId,
    required this.pharmacyId,
    required this.medicineId,
    required this.medicineName,
    this.activeIngredient,
    this.dosageForm,
    this.isEmergencySupply = false,
    this.prescriptionRequired = false,
    required this.stockQuantity,
    this.unitPrice,
  });

  final String inventoryId;
  final String pharmacyId;
  final String medicineId;
  final String medicineName;
  final String? activeIngredient;
  final String? dosageForm;
  final bool isEmergencySupply;
  final bool prescriptionRequired;
  final int stockQuantity;
  final double? unitPrice;

  factory PharmacyInventoryItem.fromJson(Map<String, dynamic> json) =>
      PharmacyInventoryItem(
        inventoryId: (json['inventoryId'] ?? json['id'] ?? '').toString(),
        pharmacyId: json['pharmacyId']?.toString() ?? '',
        medicineId: json['medicineId']?.toString() ?? '',
        medicineName: json['medicineName'] as String? ?? 'Medicine',
        activeIngredient: json['activeIngredient'] as String?,
        dosageForm: json['dosageForm'] as String?,
        isEmergencySupply: json['isEmergencySupply'] as bool? ?? false,
        prescriptionRequired: json['prescriptionRequired'] as bool? ?? false,
        stockQuantity: (json['stockQuantity'] as num?)?.toInt() ?? 0,
        unitPrice: (json['unitPrice'] as num?)?.toDouble(),
      );
}

class BloodBankItem {
  const BloodBankItem({
    required this.id,
    required this.name,
    required this.address,
    required this.phone,
    this.ownerUserId,
  });

  final String id;
  final String name;
  final String address;
  final String phone;
  final String? ownerUserId;

  factory BloodBankItem.fromJson(Map<String, dynamic> json) => BloodBankItem(
    id: json['id']?.toString() ?? '',
    name: json['name'] as String? ?? 'Blood Bank',
    address: json['address'] as String? ?? '',
    phone: json['phone'] as String? ?? '',
    ownerUserId: json['ownerUserId']?.toString(),
  );
}

class LaboratoryItem {
  const LaboratoryItem({
    required this.id,
    required this.name,
    required this.address,
    required this.phone,
    this.ownerUserId,
  });

  final String id;
  final String name;
  final String address;
  final String phone;
  final String? ownerUserId;

  factory LaboratoryItem.fromJson(Map<String, dynamic> json) => LaboratoryItem(
    id: json['id']?.toString() ?? '',
    name: json['name'] as String? ?? 'Laboratory',
    address: json['address'] as String? ?? '',
    phone: json['phone'] as String? ?? '',
    ownerUserId: json['ownerUserId']?.toString(),
  );
}

class LabServiceItem {
  const LabServiceItem({
    required this.id,
    required this.laboratoryId,
    required this.serviceName,
    this.category,
    this.turnaroundHours,
    this.price,
    this.preparationInstructions,
    this.available = true,
    this.homeCollectionSupported = false,
    this.sampleType,
    this.labName,
  });

  final String id;
  final String laboratoryId;
  final String serviceName;
  final String? category;
  final int? turnaroundHours;
  final double? price;
  final String? preparationInstructions;
  final bool available;
  final bool homeCollectionSupported;
  final String? sampleType;
  final String? labName;

  factory LabServiceItem.fromJson(Map<String, dynamic> json) => LabServiceItem(
    id: json['id']?.toString() ?? '',
    laboratoryId: json['laboratoryId']?.toString() ?? '',
    serviceName: json['serviceName'] as String? ?? 'Lab Test',
    category: json['category'] as String?,
    turnaroundHours: (json['turnaroundHours'] as num?)?.toInt(),
    price: (json['price'] as num?)?.toDouble(),
    preparationInstructions: json['preparationInstructions'] as String?,
    available: json['available'] as bool? ?? true,
    homeCollectionSupported: json['homeCollectionSupported'] as bool? ?? false,
    sampleType: json['sampleType'] as String?,
    labName: json['labName'] as String?,
  );
}

class MedicalProviderItem {
  const MedicalProviderItem({
    required this.id,
    required this.name,
    required this.providerType,
    required this.specialty,
    required this.address,
    required this.telemedicineEnabled,
    this.onDuty = false,
    this.ownerUserId,
    this.consultationFee,
  });

  final String id;
  final String name;
  final String providerType;
  final String specialty;
  final String address;
  final bool telemedicineEnabled;
  final bool onDuty;
  final String? ownerUserId;
  final double? consultationFee;

  factory MedicalProviderItem.fromJson(Map<String, dynamic> json) =>
      MedicalProviderItem(
        id: json['id']?.toString() ?? '',
        name: json['name'] as String? ?? 'Provider',
        providerType: json['providerType'] as String? ?? 'CLINIC',
        specialty: json['specialty'] as String? ?? 'General',
        address: json['address'] as String? ?? '',
        telemedicineEnabled: json['telemedicineEnabled'] as bool? ?? false,
        onDuty: json['onDuty'] as bool? ?? false,
        ownerUserId: json['ownerUserId']?.toString(),
        consultationFee: (json['consultationFee'] as num?)?.toDouble(),
      );
}

class LabResultFileData {
  const LabResultFileData({
    required this.bytes,
    required this.filename,
    required this.contentType,
  });

  final Uint8List bytes;
  final String filename;
  final String contentType;
}

class HealthcareRepository {
  HealthcareRepository(
    this._api, [
    this._tokenStore,
    Future<LabResultFileData> Function(String appId)? binaryDownloader,
  ]) : _binaryDownloader = binaryDownloader;

  final ApiClient _api;
  final TokenStore? _tokenStore;
  final Future<LabResultFileData> Function(String appId)? _binaryDownloader;

  Future<List<Map<String, dynamic>>> _getMapList(String path) async {
    try {
      final res = await _api.get<List<dynamic>>(path);
      return (res.data ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<Map<String, dynamic>> _safeGetMap(String path) async {
    try {
      final res = await _api.get<dynamic>(path);
      if (res.data is Map<String, dynamic>) {
        return res.data as Map<String, dynamic>;
      }
      if (res.data is Map) {
        return Map<String, dynamic>.from(res.data as Map);
      }
      return const {};
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  // --- Pharmacies & Medicines ---
  Future<List<PharmacyItem>> listPharmacies({
    bool emergencySuppliesOnly = false,
  }) async {
    final res = await _api.get<List<dynamic>>(
      '/api/pharmacies?emergencySuppliesOnly=$emergencySuppliesOnly',
    );
    return (res.data ?? const [])
        .map((e) => PharmacyItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<List<MedicineItem>> searchMedicines(
    String? query, {
    bool emergencySuppliesOnly = false,
  }) async {
    final uri = Uri(
      path: '/api/medicines/search',
      queryParameters: {
        if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
        'emergencySuppliesOnly': emergencySuppliesOnly.toString(),
      },
    );
    final list = await _getMapList(uri.toString());
    return list.map(MedicineItem.fromJson).toList();
  }

  Future<List<PharmacyInventoryItem>> getPharmacyInventory(
    String pharmacyId,
  ) async {
    final list = await _getMapList('/api/pharmacies/$pharmacyId/inventory');
    return list.map(PharmacyInventoryItem.fromJson).toList();
  }

  Future<Map<String, dynamic>> createMedicine({
    required String name,
    String? activeIngredient,
    String? dosageForm,
    String? strength,
    bool isEmergencySupply = false,
    bool prescriptionRequired = false,
  }) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/api/medicines',
      data: {
        'name': name,
        if (activeIngredient != null && activeIngredient.trim().isNotEmpty)
          'activeIngredient': activeIngredient.trim(),
        if (dosageForm != null && dosageForm.trim().isNotEmpty)
          'dosageForm': dosageForm.trim(),
        if (strength != null && strength.trim().isNotEmpty)
          'strength': strength.trim(),
        'isEmergencySupply': isEmergencySupply,
        'prescriptionRequired': prescriptionRequired,
      },
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  Future<Map<String, dynamic>> updatePharmacyInventory({
    required String pharmacyId,
    required String medicineId,
    required int stockQuantity,
    double? unitPrice,
  }) async {
    final res = await _api.put<Map<String, dynamic>>(
      '/api/pharmacies/$pharmacyId/inventory/$medicineId',
      data: {
        'stockQuantity': stockQuantity,
        'unitPrice': ?unitPrice,
      },
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  Future<Map<String, dynamic>> placeMedicineOrder({
    required String pharmacyId,
    required String medicineId,
    required int quantity,
    required bool deliveryRequested,
    String? deliveryAddress,
    String? prescriptionReference,
  }) async {
    try {
      final res = await _api.post<Map<String, dynamic>>(
        '/api/pharmacies/orders',
        data: {
          'pharmacyId': pharmacyId,
          'medicineId': medicineId,
          'quantity': quantity,
          'deliveryRequested': deliveryRequested,
          if (deliveryAddress != null && deliveryAddress.trim().isNotEmpty)
            'deliveryAddress': deliveryAddress.trim(),
          if (prescriptionReference != null &&
              prescriptionReference.trim().isNotEmpty)
            'prescriptionReference': prescriptionReference.trim(),
        },
      );
      return Map<String, dynamic>.from(res.data ?? const {});
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<List<Map<String, dynamic>>> myMedicineOrders() =>
      _getMapList('/api/pharmacies/orders/mine');

  Future<List<Map<String, dynamic>>> listPharmacyOrders(String pharmacyId) =>
      _getMapList('/api/pharmacies/$pharmacyId/orders');

  Future<Map<String, dynamic>> verifyPrescription({
    required String orderId,
    required bool approved,
    String? reason,
  }) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/api/pharmacies/orders/$orderId/verify-prescription',
      data: {
        'approved': approved,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  Future<Map<String, dynamic>> submitMedicineDonation({
    required String pharmacyId,
    String? medicineId,
    required String medicineName,
    required int quantity,
    required String expiryDateIso,
    required bool sealedPackagingConfirmed,
    required bool isPrescriptionMedicine,
    String? batchNumber,
  }) async {
    try {
      final res = await _api.post<Map<String, dynamic>>(
        '/api/medicine-donations',
        data: {
          'pharmacyId': pharmacyId,
          'medicineId': ?medicineId,
          'medicineName': medicineName,
          'quantity': quantity,
          'expiryDate': expiryDateIso,
          'sealedPackagingConfirmed': sealedPackagingConfirmed,
          'isPrescriptionMedicine': isPrescriptionMedicine,
          if (batchNumber != null && batchNumber.trim().isNotEmpty)
            'batchNumber': batchNumber.trim(),
        },
      );
      return Map<String, dynamic>.from(res.data ?? const {});
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<List<Map<String, dynamic>>> myMedicineDonations() =>
      _getMapList('/api/medicine-donations/mine');

  Future<List<Map<String, dynamic>>> listMedicineDonations() =>
      _getMapList('/api/medicine-donations');

  Future<Map<String, dynamic>> reviewMedicineDonation({
    required String id,
    required String status,
    String? rejectionReason,
  }) async {
    final res = await _api.patch<Map<String, dynamic>>(
      '/api/medicine-donations/$id/review',
      data: {
        'status': status,
        if (rejectionReason != null && rejectionReason.trim().isNotEmpty)
          'rejectionReason': rejectionReason.trim(),
      },
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  Future<Map<String, dynamic>> createMedicineAssistanceRequest({
    String? pharmacyId,
    required String requestedMedicineName,
    required int quantityRequested,
    String? prescriptionReference,
    String? justificationNotes,
  }) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/api/medicine-assistance-requests',
      data: {
        'pharmacyId': ?pharmacyId,
        'requestedMedicineName': requestedMedicineName,
        'quantityRequested': quantityRequested,
        if (prescriptionReference != null &&
            prescriptionReference.trim().isNotEmpty)
          'prescriptionReference': prescriptionReference.trim(),
        if (justificationNotes != null &&
            justificationNotes.trim().isNotEmpty)
          'justificationNotes': justificationNotes.trim(),
      },
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  Future<List<Map<String, dynamic>>> myMedicineAssistanceRequests() =>
      _getMapList('/api/medicine-assistance-requests/mine');

  Future<List<Map<String, dynamic>>> listMedicineAssistanceRequests() =>
      _getMapList('/api/medicine-assistance-requests');

  Future<Map<String, dynamic>> allocateAssistance({
    required String id,
    String? donationId,
    required String status,
    String? reviewNotes,
  }) async {
    final res = await _api.patch<Map<String, dynamic>>(
      '/api/medicine-assistance-requests/$id/allocate',
      data: {
        'donationId': ?donationId,
        'status': status,
        if (reviewNotes != null && reviewNotes.trim().isNotEmpty)
          'reviewNotes': reviewNotes.trim(),
      },
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  Future<Map<String, dynamic>> createDelivery({
    required String orderId,
    String? courierName,
    String? courierPhone,
    int? etaMinutes,
    String? deliveryAddress,
  }) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/api/medical-deliveries',
      data: {
        'orderId': orderId,
        if (courierName != null && courierName.trim().isNotEmpty)
          'courierName': courierName.trim(),
        if (courierPhone != null && courierPhone.trim().isNotEmpty)
          'courierPhone': courierPhone.trim(),
        'etaMinutes': ?etaMinutes,
        if (deliveryAddress != null && deliveryAddress.trim().isNotEmpty)
          'deliveryAddress': deliveryAddress.trim(),
      },
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  Future<Map<String, dynamic>> trackDelivery(String trackingCode) async {
    final res = await _api.get<Map<String, dynamic>>(
      '/api/medical-deliveries/track/${Uri.encodeComponent(trackingCode)}',
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  Future<Map<String, dynamic>> orderEmergencySupply({
    required String pharmacyId,
    required String deliveryAddress,
  }) async {
    final invRes = await _api.get<List<dynamic>>(
      '/api/pharmacies/$pharmacyId/inventory',
    );
    final items = (invRes.data ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .where(
          (e) =>
              e['prescriptionRequired'] != true &&
              ((e['stockQuantity'] as num?) ?? 0) > 0,
        )
        .toList();
    if (items.isEmpty) {
      throw StateError('No non-prescription emergency supplies in stock.');
    }
    final first = items.first;
    final res = await _api.post<Map<String, dynamic>>(
      '/api/pharmacies/orders',
      data: {
        'pharmacyId': pharmacyId,
        'medicineId': first['medicineId'],
        'quantity': 1,
        'deliveryRequested': true,
        'deliveryAddress': deliveryAddress,
      },
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  // --- Blood Bank ---
  Future<List<BloodBankItem>> listBloodBanks() async {
    final res = await _api.get<List<dynamic>>('/api/blood-banks');
    return (res.data ?? const [])
        .map((e) => BloodBankItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> createBloodRequest({
    required String bloodGroup,
    required int unitsRequested,
    String urgency = 'URGENT',
    String? bloodBankId,
  }) async {
    await _api.post<Map<String, dynamic>>(
      '/api/blood-requests',
      data: {
        'bloodGroup': bloodGroup,
        'unitsRequested': unitsRequested,
        'urgency': urgency,
        'bloodBankId': ?bloodBankId,
      },
    );
  }

  Future<List<Map<String, dynamic>>> listBloodRequests() =>
      _getMapList('/api/blood-requests');

  Future<Map<String, dynamic>> updateBloodInventory({
    required String bankId,
    required String bloodGroup,
    required int unitsAvailable,
  }) async {
    final res = await _api.put<Map<String, dynamic>>(
      '/api/blood-banks/$bankId/inventory/${Uri.encodeComponent(bloodGroup)}',
      data: {'unitsAvailable': unitsAvailable},
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  Future<Map<String, dynamic>> updateBloodRequestStatus({
    required String reqId,
    required String status,
    String? bloodBankId,
    String? note,
  }) async {
    final res = await _api.patch<Map<String, dynamic>>(
      '/api/blood-requests/$reqId/status',
      data: {
        'status': status,
        'bloodBankId': ?bloodBankId,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  Future<Map<String, dynamic>> getMatchingDonors(String reqId) =>
      _safeGetMap('/api/blood-requests/$reqId/matching-donors');

  Future<Map<String, dynamic>?> getMyBloodDonorProfile() async {
    try {
      final map = await _safeGetMap('/api/blood-donors/me');
      return map.isEmpty ? null : map;
    } on ApiFailure catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  Future<Map<String, dynamic>> upsertMyBloodDonorProfile({
    required String reportedBloodGroup,
    required bool available,
    required bool eligibilityDisclaimerAccepted,
    String? lastDonationDateIso,
    double? latitude,
    double? longitude,
    String? notes,
  }) async {
    final res = await _api.put<Map<String, dynamic>>(
      '/api/blood-donors/me',
      data: {
        'reportedBloodGroup': reportedBloodGroup,
        'available': available,
        'eligibilityDisclaimerAccepted': eligibilityDisclaimerAccepted,
        if (lastDonationDateIso != null && lastDonationDateIso.isNotEmpty)
          'lastDonationDate': lastDonationDateIso,
        'latitude': ?latitude,
        'longitude': ?longitude,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  Future<Map<String, dynamic>> createBloodDonationOffer({
    String? bloodBankId,
    String? bloodRequestId,
    required String reportedBloodGroup,
    required int unitsOffered,
  }) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/api/blood-donation-offers',
      data: {
        'bloodBankId': ?bloodBankId,
        'bloodRequestId': ?bloodRequestId,
        'reportedBloodGroup': reportedBloodGroup,
        'unitsOffered': unitsOffered,
      },
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  Future<List<Map<String, dynamic>>> myBloodDonationOffers() =>
      _getMapList('/api/blood-donation-offers/mine');

  Future<List<Map<String, dynamic>>> listBloodDonationOffers() =>
      _getMapList('/api/blood-donation-offers');

  Future<Map<String, dynamic>> updateBloodOfferStatus({
    required String offerId,
    required String status,
    bool? creditInventory,
    String? staffNotes,
  }) async {
    final res = await _api.patch<Map<String, dynamic>>(
      '/api/blood-donation-offers/$offerId/status',
      data: {
        'status': status,
        'creditInventory': ?creditInventory,
        if (staffNotes != null && staffNotes.trim().isNotEmpty)
          'staffNotes': staffNotes.trim(),
      },
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  // --- Laboratories ---
  Future<List<LaboratoryItem>> listLaboratories() async {
    final res = await _api.get<List<dynamic>>('/api/laboratories');
    return (res.data ?? const [])
        .map(
          (e) => LaboratoryItem.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
  }

  Future<List<LabServiceItem>> listLabServices(String labId) async {
    final list = await _getMapList('/api/laboratories/$labId/services');
    return list.map(LabServiceItem.fromJson).toList();
  }

  Future<LabServiceItem> createLabService({
    required String labId,
    required String serviceName,
    String? category,
    int? turnaroundHours,
    double? price,
    String? preparationInstructions,
    bool homeCollectionSupported = false,
    String? sampleType,
  }) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/api/laboratories/$labId/services',
      data: {
        'serviceName': serviceName,
        if (category != null && category.trim().isNotEmpty)
          'category': category.trim(),
        'turnaroundHours': ?turnaroundHours,
        'price': ?price,
        if (preparationInstructions != null &&
            preparationInstructions.trim().isNotEmpty)
          'preparationInstructions': preparationInstructions.trim(),
        'available': true,
        'homeCollectionSupported': homeCollectionSupported,
        if (sampleType != null && sampleType.trim().isNotEmpty)
          'sampleType': sampleType.trim(),
      },
    );
    return LabServiceItem.fromJson(Map<String, dynamic>.from(res.data ?? const {}));
  }

  Future<LabServiceItem> updateLabService({
    required String labId,
    required String serviceId,
    bool? available,
    bool? homeCollectionSupported,
    String? preparationInstructions,
    double? price,
  }) async {
    final res = await _api.patch<Map<String, dynamic>>(
      '/api/laboratories/$labId/services/$serviceId',
      data: {
        'available': ?available,
        'homeCollectionSupported': ?homeCollectionSupported,
        if (preparationInstructions != null)
          'preparationInstructions': preparationInstructions,
        'price': ?price,
      },
    );
    return LabServiceItem.fromJson(Map<String, dynamic>.from(res.data ?? const {}));
  }

  Future<Map<String, dynamic>> bookLabAppointment({
    required String labId,
    required String serviceId,
    DateTime? scheduledAt,
    bool homeCollection = false,
    String? collectionAddress,
  }) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/api/lab-appointments',
      data: {
        'laboratoryId': labId,
        'labServiceId': serviceId,
        if (scheduledAt != null)
          'scheduledAt': scheduledAt.toUtc().toIso8601String(),
        'homeCollection': homeCollection,
        if (collectionAddress != null && collectionAddress.trim().isNotEmpty)
          'collectionAddress': collectionAddress.trim(),
      },
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  Future<Map<String, dynamic>> bookFirstLabService(String labId) async {
    final svcs = await listLabServices(labId);
    if (svcs.isEmpty) {
      throw StateError('No lab services available.');
    }
    return bookLabAppointment(labId: labId, serviceId: svcs.first.id);
  }

  Future<List<Map<String, dynamic>>> myLabAppointments() =>
      _getMapList('/api/lab-appointments/mine');

  Future<Map<String, dynamic>> getLabReport(String appId) =>
      _safeGetMap('/api/lab-appointments/$appId/report');

  Future<LabResultFileData> downloadLabResultFile(String appId) async {
    if (_binaryDownloader != null) {
      return _binaryDownloader(appId);
    }
    final token = await _tokenStore?.readAccess();
    final dio = Dio(
      BaseOptions(
        baseUrl: AppConfig.apiBaseUrl,
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 15),
        responseType: ResponseType.bytes,
        headers: {
          if (token != null && token.isNotEmpty)
            'Authorization': 'Bearer $token',
        },
      ),
    );
    try {
      final res = await dio.get<List<int>>(
        '/api/lab-appointments/$appId/result-file',
      );
      final bytes = Uint8List.fromList(res.data ?? const []);
      final disp = res.headers.value('content-disposition') ?? '';
      final match = RegExp(r'filename="?([^";]+)"?').firstMatch(disp);
      final filename = match?.group(1) ?? 'lab-result-$appId.bin';
      final contentType =
          res.headers.value('content-type') ?? 'application/octet-stream';
      return LabResultFileData(
        bytes: bytes,
        filename: filename,
        contentType: contentType,
      );
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<Map<String, dynamic>> uploadLabResultFile({
    required String appId,
    required Uint8List bytes,
    required String filename,
    String? mimeType,
  }) async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(
        bytes,
        filename: filename,
        contentType: mimeType != null ? DioMediaType.parse(mimeType) : null,
      ),
    });
    final res = await _api.post<Map<String, dynamic>>(
      '/api/lab-appointments/$appId/result-file',
      data: form,
      options: Options(contentType: 'multipart/form-data'),
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  // --- Medical Providers / Doctors ---
  Future<List<MedicalProviderItem>> listMedicalProviders({String? type}) async {
    final path = type != null
        ? '/api/medical-providers?type=${Uri.encodeQueryComponent(type)}'
        : '/api/medical-providers';
    final res = await _api.get<List<dynamic>>(path);
    return (res.data ?? const [])
        .map(
          (e) =>
              MedicalProviderItem.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
  }

  Future<Map<String, dynamic>> bookProviderVisit({
    required String providerId,
    required String chiefComplaint,
    bool telemedicine = false,
    DateTime? scheduledAt,
  }) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/api/provider-appointments',
      data: {
        'providerId': providerId,
        'appointmentType': telemedicine ? 'TELEMEDICINE' : 'IN_PERSON',
        'chiefComplaint': chiefComplaint,
        if (scheduledAt != null)
          'scheduledAt': scheduledAt.toUtc().toIso8601String(),
      },
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  Future<List<Map<String, dynamic>>> myProviderAppointments() =>
      _getMapList('/api/provider-appointments/mine');

  Future<Map<String, dynamic>> cancelProviderAppointment(String appId) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/api/provider-appointments/$appId/cancel',
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  Future<Map<String, dynamic>?> getMyDoctorProfile() async {
    final map = await _safeGetMap('/api/medical-providers/me');
    return map.isEmpty ? null : map;
  }

  Future<Map<String, dynamic>> updateMyDoctorDuty({
    required bool onDuty,
    bool? telemedicineEnabled,
  }) async {
    final res = await _api.put<Map<String, dynamic>>(
      '/api/medical-providers/me/duty',
      data: {
        'onDuty': onDuty,
        'telemedicineEnabled': ?telemedicineEnabled,
      },
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  Future<Map<String, dynamic>> getMyDoctorCases() =>
      _safeGetMap('/api/doctors/me/cases');

  // --- Hospital Cases & Capabilities ---
  Future<Map<String, dynamic>> getMyHospitalCases() =>
      _safeGetMap('/api/hospitals/me/cases');

  Future<Map<String, dynamic>> acknowledgeHospitalCase({
    required String incidentId,
    required bool accepted,
    String? notes,
  }) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/api/hospitals/me/cases/$incidentId/acknowledge',
      data: {
        'accepted': accepted,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }

  Future<Map<String, dynamic>> getHospitalPartnerStatus() =>
      _safeGetMap('/api/hospital-partner/me');

  Future<Map<String, dynamic>> updateHospitalCapabilities({
    required String hospitalId,
    int? erBedsAvailable,
    int? icuBedsAvailable,
    int? totalErBeds,
    int? totalIcuBeds,
  }) async {
    final res = await _api.patch<Map<String, dynamic>>(
      '/api/hospitals/$hospitalId/capabilities',
      data: {
        'erBedsAvailable': ?erBedsAvailable,
        'icuBedsAvailable': ?icuBedsAvailable,
        'totalErBeds': ?totalErBeds,
        'totalIcuBeds': ?totalIcuBeds,
      },
    );
    return Map<String, dynamic>.from(res.data ?? const {});
  }
}

final healthcareRepositoryProvider = Provider<HealthcareRepository>(
  (ref) => HealthcareRepository(
    ref.read(apiClientProvider),
    ref.read(tokenStoreProvider),
  ),
);

final pharmaciesProvider = FutureProvider<List<PharmacyItem>>(
  (ref) => ref.read(healthcareRepositoryProvider).listPharmacies(),
);

final bloodBanksProvider = FutureProvider<List<BloodBankItem>>(
  (ref) => ref.read(healthcareRepositoryProvider).listBloodBanks(),
);

final laboratoriesProvider = FutureProvider<List<LaboratoryItem>>(
  (ref) => ref.read(healthcareRepositoryProvider).listLaboratories(),
);

final medicalProvidersProvider = FutureProvider<List<MedicalProviderItem>>(
  (ref) => ref.read(healthcareRepositoryProvider).listMedicalProviders(),
);
