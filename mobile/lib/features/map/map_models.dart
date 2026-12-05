import '../resources/resource_repository.dart';

class MapIncidentMarker {
  const MapIncidentMarker({
    required this.id,
    required this.emergencyType,
    required this.priority,
    required this.status,
    required this.latitude,
    required this.longitude,
    required this.assignedResponderCount,
    this.createdAt,
    this.triagePriority,
    this.notesSummary,
  });

  final String id;
  final String emergencyType;
  final String priority;
  final String status;
  final double latitude;
  final double longitude;
  final int assignedResponderCount;
  final DateTime? createdAt;
  final String? triagePriority;
  final String? notesSummary;

  factory MapIncidentMarker.fromJson(Map<String, dynamic> json) =>
      MapIncidentMarker(
        id: json['id'] as String,
        emergencyType: json['emergencyType'] as String? ?? 'OTHER',
        priority: json['priority'] as String? ?? 'STANDARD',
        status: json['status'] as String? ?? 'NEW',
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        assignedResponderCount:
            (json['assignedResponderCount'] as num?)?.toInt() ?? 0,
        createdAt: json['createdAt'] == null
            ? null
            : DateTime.tryParse(json['createdAt'].toString()),
        triagePriority: json['triagePriority'] as String?,
        notesSummary: json['notesSummary'] as String?,
      );
}

class MapResponderMarker {
  const MapResponderMarker({
    required this.volunteerId,
    required this.displayName,
    required this.latitude,
    required this.longitude,
    required this.available,
    this.activeMissionId,
    this.taskType,
    this.distanceKm,
    this.skills = const [],
  });

  final String volunteerId;
  final String displayName;
  final double latitude;
  final double longitude;
  final bool available;
  final String? activeMissionId;
  final String? taskType;
  final double? distanceKm;
  final List<String> skills;

  factory MapResponderMarker.fromJson(Map<String, dynamic> json) =>
      MapResponderMarker(
        volunteerId: json['volunteerId'] as String,
        displayName: json['displayName'] as String? ?? 'Responder',
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        available: json['available'] as bool? ?? false,
        activeMissionId: json['activeMissionId'] as String?,
        taskType: json['taskType'] as String?,
        distanceKm: (json['distanceKm'] as num?)?.toDouble(),
        skills:
            (json['skills'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
      );
}

class MapPharmacyMarker {
  const MapPharmacyMarker({
    required this.id,
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
    this.phone,
    this.openingHours,
    this.emergencySuppliesAvailable = false,
    this.distanceKm,
  });

  final String id;
  final String name;
  final String address;
  final double latitude;
  final double longitude;
  final String? phone;
  final String? openingHours;
  final bool emergencySuppliesAvailable;
  final double? distanceKm;

  factory MapPharmacyMarker.fromJson(Map<String, dynamic> json) =>
      MapPharmacyMarker(
        id: json['id'].toString(),
        name: json['name'] as String? ?? 'Pharmacy',
        address: json['address'] as String? ?? '',
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        phone: json['phone'] as String?,
        openingHours: json['openingHours'] as String?,
        emergencySuppliesAvailable:
            json['emergencySuppliesAvailable'] as bool? ?? false,
        distanceKm: (json['distanceKm'] as num?)?.toDouble(),
      );
}

class MapBloodBankMarker {
  const MapBloodBankMarker({
    required this.id,
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
    this.phone,
    this.distanceKm,
  });

  final String id;
  final String name;
  final String address;
  final double latitude;
  final double longitude;
  final String? phone;
  final double? distanceKm;

  factory MapBloodBankMarker.fromJson(Map<String, dynamic> json) =>
      MapBloodBankMarker(
        id: json['id'].toString(),
        name: json['name'] as String? ?? 'Blood Bank',
        address: json['address'] as String? ?? '',
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        phone: json['phone'] as String?,
        distanceKm: (json['distanceKm'] as num?)?.toDouble(),
      );
}

class MapLaboratoryMarker {
  const MapLaboratoryMarker({
    required this.id,
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
    this.phone,
    this.distanceKm,
  });

  final String id;
  final String name;
  final String address;
  final double latitude;
  final double longitude;
  final String? phone;
  final double? distanceKm;

  factory MapLaboratoryMarker.fromJson(Map<String, dynamic> json) =>
      MapLaboratoryMarker(
        id: json['id'].toString(),
        name: json['name'] as String? ?? 'Laboratory',
        address: json['address'] as String? ?? '',
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        phone: json['phone'] as String?,
        distanceKm: (json['distanceKm'] as num?)?.toDouble(),
      );
}

class MapProviderMarker {
  const MapProviderMarker({
    required this.id,
    required this.name,
    required this.providerType,
    this.specialty,
    required this.address,
    required this.latitude,
    required this.longitude,
    this.phone,
    this.telemedicineEnabled = false,
    this.onDuty = false,
    this.distanceKm,
  });

  final String id;
  final String name;
  final String providerType;
  final String? specialty;
  final String address;
  final double latitude;
  final double longitude;
  final String? phone;
  final bool telemedicineEnabled;
  final bool onDuty;
  final double? distanceKm;

  factory MapProviderMarker.fromJson(Map<String, dynamic> json) =>
      MapProviderMarker(
        id: json['id'].toString(),
        name: json['name'] as String? ?? 'Medical Provider',
        providerType: json['providerType'] as String? ?? 'DOCTOR',
        specialty: json['specialty'] as String?,
        address: json['address'] as String? ?? '',
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        phone: json['phone'] as String?,
        telemedicineEnabled: json['telemedicineEnabled'] as bool? ?? false,
        onDuty: json['onDuty'] as bool? ?? false,
        distanceKm: (json['distanceKm'] as num?)?.toDouble(),
      );
}

class MapLatLon {
  const MapLatLon(this.latitude, this.longitude);
  final double latitude;
  final double longitude;
}

class MapActiveRoute {
  const MapActiveRoute({
    required this.incidentId,
    required this.routeType,
    required this.label,
    required this.coordinates,
    required this.distanceMeters,
    required this.estimatedDurationSeconds,
    required this.providerMode,
  });

  final String incidentId;
  final String routeType;
  final String label;
  final List<MapLatLon> coordinates;
  final double distanceMeters;
  final int estimatedDurationSeconds;
  final String providerMode;

  factory MapActiveRoute.fromJson(Map<String, dynamic> json) => MapActiveRoute(
    incidentId: json['incidentId']?.toString() ?? '',
    routeType: json['routeType'] as String? ?? 'INCIDENT_TO_HOSPITAL',
    label: json['label'] as String? ?? '',
    coordinates: _parseCoordPairs(json['coordinates']),
    distanceMeters: (json['distanceMeters'] as num?)?.toDouble() ?? 0.0,
    estimatedDurationSeconds:
        (json['estimatedDurationSeconds'] as num?)?.toInt() ?? 0,
    providerMode: json['providerMode'] as String? ?? 'HAVERSINE_FALLBACK',
  );
}

class MapRouteResult {
  const MapRouteResult({
    required this.coordinates,
    required this.distanceMeters,
    required this.estimatedDurationSeconds,
    required this.providerMode,
    required this.attribution,
    required this.disclaimer,
  });

  final List<MapLatLon> coordinates;
  final double distanceMeters;
  final int estimatedDurationSeconds;
  final String providerMode;
  final String attribution;
  final String disclaimer;

  int get estimatedMinutes =>
      estimatedDurationSeconds <= 0 ? 0 : (estimatedDurationSeconds / 60).ceil();

  factory MapRouteResult.fromJson(Map<String, dynamic> json) => MapRouteResult(
    coordinates: _parseCoordPairs(json['coordinates']),
    distanceMeters: (json['distanceMeters'] as num?)?.toDouble() ?? 0.0,
    estimatedDurationSeconds:
        (json['estimatedDurationSeconds'] as num?)?.toInt() ?? 0,
    providerMode: json['providerMode'] as String? ?? 'HAVERSINE_FALLBACK',
    attribution: json['attribution'] as String? ?? '',
    disclaimer: json['disclaimer'] as String? ?? '',
  );
}

List<MapLatLon> _parseCoordPairs(dynamic raw) {
  if (raw is! List) return const [];
  final out = <MapLatLon>[];
  for (final pt in raw) {
    if (pt is List && pt.length >= 2 && pt[0] is num && pt[1] is num) {
      out.add(MapLatLon((pt[0] as num).toDouble(), (pt[1] as num).toDouble()));
    }
  }
  return out;
}

class MapFeed {
  const MapFeed({
    required this.prototypeDisclaimer,
    required this.roleScope,
    this.generatedAt,
    this.incidents = const [],
    this.responders = const [],
    this.hospitals = const [],
    this.aeds = const [],
    this.ambulances = const [],
    this.pharmacies = const [],
    this.bloodBanks = const [],
    this.laboratories = const [],
    this.medicalProviders = const [],
    this.routes = const [],
  });

  final String prototypeDisclaimer;
  final String roleScope;
  final DateTime? generatedAt;
  final List<MapIncidentMarker> incidents;
  final List<MapResponderMarker> responders;
  final List<HospitalResource> hospitals;
  final List<AedResource> aeds;
  final List<AmbulanceResource> ambulances;
  final List<MapPharmacyMarker> pharmacies;
  final List<MapBloodBankMarker> bloodBanks;
  final List<MapLaboratoryMarker> laboratories;
  final List<MapProviderMarker> medicalProviders;
  final List<MapActiveRoute> routes;

  bool get isEmpty =>
      incidents.isEmpty &&
      responders.isEmpty &&
      hospitals.isEmpty &&
      aeds.isEmpty &&
      ambulances.isEmpty &&
      pharmacies.isEmpty &&
      bloodBanks.isEmpty &&
      laboratories.isEmpty &&
      medicalProviders.isEmpty;

  factory MapFeed.fromJson(Map<String, dynamic> json) => MapFeed(
    prototypeDisclaimer:
        json['prototypeDisclaimer'] as String? ??
        'Prototype coordination map — not live traffic routing or certified medical dispatch.',
    roleScope: json['roleScope'] as String? ?? 'USER',
    generatedAt: json['generatedAt'] == null
        ? null
        : DateTime.tryParse(json['generatedAt'].toString()),
    incidents:
        (json['incidents'] as List<dynamic>?)
            ?.map(
              (e) => MapIncidentMarker.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList() ??
        const [],
    responders:
        (json['responders'] as List<dynamic>?)
            ?.map(
              (e) => MapResponderMarker.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList() ??
        const [],
    hospitals:
        (json['hospitals'] as List<dynamic>?)
            ?.map(
              (e) => HospitalResource.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList() ??
        const [],
    aeds:
        (json['aeds'] as List<dynamic>?)
            ?.map(
              (e) => AedResource.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList() ??
        const [],
    ambulances:
        (json['ambulances'] as List<dynamic>?)
            ?.map(
              (e) => AmbulanceResource.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList() ??
        const [],
    pharmacies:
        (json['pharmacies'] as List<dynamic>?)
            ?.map(
              (e) => MapPharmacyMarker.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList() ??
        const [],
    bloodBanks:
        (json['bloodBanks'] as List<dynamic>?)
            ?.map(
              (e) => MapBloodBankMarker.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList() ??
        const [],
    laboratories:
        (json['laboratories'] as List<dynamic>?)
            ?.map(
              (e) => MapLaboratoryMarker.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList() ??
        const [],
    medicalProviders:
        (json['medicalProviders'] as List<dynamic>?)
            ?.map(
              (e) => MapProviderMarker.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList() ??
        const [],
    routes:
        (json['routes'] as List<dynamic>?)
            ?.map(
              (e) =>
                  MapActiveRoute.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList() ??
        const [],
  );
}

class MapFilterState {
  const MapFilterState({
    this.priorities = const {},
    this.statuses = const {},
    this.emergencyTypes = const {},
    this.includeIncidents = true,
    this.includeResponders = true,
    this.includeHospitals = true,
    this.includeAeds = false,
    this.includeAmbulances = false,
    this.includePharmacies = false,
    this.includeBloodBanks = false,
    this.includeLaboratories = false,
    this.includeProviders = false,
    this.includeRoutes = true,
    this.radiusKm,
  });

  final Set<String> priorities;
  final Set<String> statuses;
  final Set<String> emergencyTypes;
  final bool includeIncidents;
  final bool includeResponders;
  final bool includeHospitals;
  final bool includeAeds;
  final bool includeAmbulances;
  final bool includePharmacies;
  final bool includeBloodBanks;
  final bool includeLaboratories;
  final bool includeProviders;
  final bool includeRoutes;
  final double? radiusKm;

  factory MapFilterState.forRoles(List<String> roles) {
    final upper = roles.map((r) => r.toUpperCase()).toSet();
    final isEmsOrAdmin = upper.contains('EMS') || upper.contains('ADMIN');
    final isVolunteer = upper.contains('VOLUNTEER');
    final isHospital = upper.contains('HOSPITAL');
    return MapFilterState(
      includeIncidents: true,
      includeResponders: true,
      includeHospitals: true,
      includeAeds: isVolunteer || !isEmsOrAdmin,
      includeAmbulances: isEmsOrAdmin || isHospital || isVolunteer,
      includeRoutes: true,
    );
  }

  int get activeFilterCount {
    var count = 0;
    if (priorities.isNotEmpty) count++;
    if (statuses.isNotEmpty) count++;
    if (emergencyTypes.isNotEmpty) count++;
    if (radiusKm != null) count++;
    return count;
  }

  MapFilterState copyWith({
    Set<String>? priorities,
    Set<String>? statuses,
    Set<String>? emergencyTypes,
    bool? includeIncidents,
    bool? includeResponders,
    bool? includeHospitals,
    bool? includeAeds,
    bool? includeAmbulances,
    bool? includePharmacies,
    bool? includeBloodBanks,
    bool? includeLaboratories,
    bool? includeProviders,
    bool? includeRoutes,
    double? radiusKm,
    bool clearRadius = false,
  }) => MapFilterState(
    priorities: priorities ?? this.priorities,
    statuses: statuses ?? this.statuses,
    emergencyTypes: emergencyTypes ?? this.emergencyTypes,
    includeIncidents: includeIncidents ?? this.includeIncidents,
    includeResponders: includeResponders ?? this.includeResponders,
    includeHospitals: includeHospitals ?? this.includeHospitals,
    includeAeds: includeAeds ?? this.includeAeds,
    includeAmbulances: includeAmbulances ?? this.includeAmbulances,
    includePharmacies: includePharmacies ?? this.includePharmacies,
    includeBloodBanks: includeBloodBanks ?? this.includeBloodBanks,
    includeLaboratories: includeLaboratories ?? this.includeLaboratories,
    includeProviders: includeProviders ?? this.includeProviders,
    includeRoutes: includeRoutes ?? this.includeRoutes,
    radiusKm: clearRadius ? null : (radiusKm ?? this.radiusKm),
  );

  Map<String, String> toQueryParameters({double? lat, double? lon}) {
    final params = <String, String>{
      'includeIncidents': includeIncidents.toString(),
      'includeResponders': includeResponders.toString(),
      'includeHospitals': includeHospitals.toString(),
      'includeAeds': includeAeds.toString(),
      'includeAmbulances': includeAmbulances.toString(),
      'includePharmacies': includePharmacies.toString(),
      'includeBloodBanks': includeBloodBanks.toString(),
      'includeLaboratories': includeLaboratories.toString(),
      'includeProviders': includeProviders.toString(),
      'includeRoutes': includeRoutes.toString(),
    };
    if (priorities.isNotEmpty) {
      params['priority'] = priorities.join(',');
    }
    if (statuses.isNotEmpty) {
      params['status'] = statuses.join(',');
    }
    if (emergencyTypes.isNotEmpty) {
      params['emergencyType'] = emergencyTypes.join(',');
    }
    if (lat != null && lon != null && radiusKm != null) {
      params['lat'] = lat.toStringAsFixed(6);
      params['lon'] = lon.toStringAsFixed(6);
      params['radiusKm'] = radiusKm!.toStringAsFixed(1);
    }
    return params;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MapFilterState &&
          _setEquals(priorities, other.priorities) &&
          _setEquals(statuses, other.statuses) &&
          _setEquals(emergencyTypes, other.emergencyTypes) &&
          includeIncidents == other.includeIncidents &&
          includeResponders == other.includeResponders &&
          includeHospitals == other.includeHospitals &&
          includeAeds == other.includeAeds &&
          includeAmbulances == other.includeAmbulances &&
          includePharmacies == other.includePharmacies &&
          includeBloodBanks == other.includeBloodBanks &&
          includeLaboratories == other.includeLaboratories &&
          includeProviders == other.includeProviders &&
          includeRoutes == other.includeRoutes &&
          radiusKm == other.radiusKm;

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(priorities),
    Object.hashAllUnordered(statuses),
    Object.hashAllUnordered(emergencyTypes),
    includeIncidents,
    includeResponders,
    includeHospitals,
    includeAeds,
    includeAmbulances,
    includePharmacies,
    includeBloodBanks,
    includeLaboratories,
    includeProviders,
    includeRoutes,
    radiusKm,
  );

  static bool _setEquals(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);
}
