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
  });

  final String prototypeDisclaimer;
  final String roleScope;
  final DateTime? generatedAt;
  final List<MapIncidentMarker> incidents;
  final List<MapResponderMarker> responders;
  final List<HospitalResource> hospitals;
  final List<AedResource> aeds;
  final List<AmbulanceResource> ambulances;

  bool get isEmpty =>
      incidents.isEmpty &&
      responders.isEmpty &&
      hospitals.isEmpty &&
      aeds.isEmpty &&
      ambulances.isEmpty;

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
    radiusKm: clearRadius ? null : (radiusKm ?? this.radiusKm),
  );

  Map<String, String> toQueryParameters({double? lat, double? lon}) {
    final params = <String, String>{
      'includeIncidents': includeIncidents.toString(),
      'includeResponders': includeResponders.toString(),
      'includeHospitals': includeHospitals.toString(),
      'includeAeds': includeAeds.toString(),
      'includeAmbulances': includeAmbulances.toString(),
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
    radiusKm,
  );

  static bool _setEquals(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);
}
