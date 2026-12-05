import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' as flutter_map;
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/location/location_service.dart';
import '../../core/theme/app_theme.dart';
import 'app_widgets.dart';

/// The public OSM endpoint and package identifier required by the tile policy.
const smartAidOsmTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const smartAidOsmUserAgentPackageName = 'com.smartaid.mobile';

/// Marker priority level for emergency incidents.
enum EmergencyMarkerPriority {
  critical,
  high,
  standard;

  Color get color => switch (this) {
    critical => AppTheme.emergencyRed,
    high => AppTheme.warning,
    standard => AppTheme.blue,
  };
}

/// Semantic category for markers displayed on [SmartAidMapView].
enum SmartAidMarkerKind {
  incident,
  responder,
  hospital,
  aed,
  ambulance,
  pharmacy,
  bloodBank,
  laboratory,
  medicalProvider;

  Color defaultColor(EmergencyMarkerPriority priority) => switch (this) {
    incident => priority.color,
    responder => AppTheme.blue,
    hospital => AppTheme.success,
    aed => const Color(0xFFD97706),
    ambulance => const Color(0xFF7C3AED),
    pharmacy => const Color(0xFF059669),
    bloodBank => const Color(0xFFB91C1C),
    laboratory => const Color(0xFF6D28D9),
    medicalProvider => const Color(0xFF0F766E),
  };

  IconData get icon => switch (this) {
    incident => Icons.location_on,
    responder => Icons.directions_car_rounded,
    hospital => Icons.local_hospital_rounded,
    aed => Icons.bolt_rounded,
    ambulance => Icons.airport_shuttle_rounded,
    pharmacy => Icons.local_pharmacy_rounded,
    bloodBank => Icons.bloodtype_rounded,
    laboratory => Icons.science_rounded,
    medicalProvider => Icons.medical_services_rounded,
  };
}

/// Incident, responder, or resource marker model for [SmartAidMapView].
class SmartAidMapMarker {
  const SmartAidMapMarker({
    required this.id,
    required this.latitude,
    required this.longitude,
    required this.title,
    this.subtitle,
    this.priority = EmergencyMarkerPriority.standard,
    this.kind,
    this.isResponder = false,
    this.isHospital = false,
    this.badgeText,
    this.onTap,
  });

  final String id;
  final double latitude;
  final double longitude;
  final String title;
  final String? subtitle;
  final EmergencyMarkerPriority priority;
  final SmartAidMarkerKind? kind;
  final bool isResponder;
  final bool isHospital;
  final String? badgeText;
  final VoidCallback? onTap;

  SmartAidMarkerKind get effectiveKind =>
      kind ??
      (isHospital
          ? SmartAidMarkerKind.hospital
          : isResponder
          ? SmartAidMarkerKind.responder
          : SmartAidMarkerKind.incident);
}

/// A route rendered over the OpenStreetMap tiles.
class SmartAidMapPolyline {
  const SmartAidMapPolyline({
    required this.id,
    required this.points,
    required this.color,
    this.width = 4,
  });

  final String id;
  final List<LatLng> points;
  final Color color;
  final double width;
}

/// Optional builder hook for deterministic widget tests.
typedef OpenStreetMapWidgetBuilder =
    Widget Function(
      BuildContext context, {
      required LatLng initialCenter,
      required double initialZoom,
      required List<SmartAidMapMarker> markers,
      required List<SmartAidMapPolyline> polylines,
      required bool showUserLocation,
    });

/// Production map view backed by OpenStreetMap tiles through [flutter_map].
///
/// Tiles use the bounded, HTTP-header-aware cache built into `flutter_map`.
/// No maps are pre-downloaded and the page remains usable when tiles fail.
class SmartAidMapView extends StatefulWidget {
  const SmartAidMapView({
    super.key,
    required this.centerLatitude,
    required this.centerLongitude,
    this.zoom = 15.0,
    this.markers = const [],
    this.polylines = const [],
    this.showUserLocation = true,
    this.showFilters = true,
    this.showPrototypeBanner = true,
    this.height = 230,
    this.onMarkerSelected,
    this.mapBuilder,
    this.locationService = const LocationService(),
  });

  final double centerLatitude;
  final double centerLongitude;
  final double zoom;
  final List<SmartAidMapMarker> markers;
  final List<SmartAidMapPolyline> polylines;
  final bool showUserLocation;
  final bool showFilters;
  final bool showPrototypeBanner;
  final double height;
  final void Function(SmartAidMapMarker marker)? onMarkerSelected;
  final OpenStreetMapWidgetBuilder? mapBuilder;
  final LocationService locationService;

  @override
  State<SmartAidMapView> createState() => _SmartAidMapViewState();
}

class _SmartAidMapViewState extends State<SmartAidMapView> {
  final flutter_map.MapController _mapController = flutter_map.MapController();
  Position? _userPosition;
  bool _locating = false;
  bool _tileLoadFailed = false;
  int _tileRetryEpoch = 0;

  bool _filterCriticalOnly = false;
  bool _showResponders = true;
  bool _showHospitals = true;
  bool _showAeds = true;
  bool _showAmbulances = true;

  bool get _isTestEnvironment {
    try {
      return !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.showUserLocation && !_isTestEnvironment) {
      _fetchUserLocation();
    }
  }

  @override
  void didUpdateWidget(covariant SmartAidMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final cameraChanged =
        (oldWidget.centerLatitude - widget.centerLatitude).abs() > 1e-6 ||
        (oldWidget.centerLongitude - widget.centerLongitude).abs() > 1e-6 ||
        (oldWidget.zoom - widget.zoom).abs() > 1e-4;
    if (cameraChanged && !_isTestEnvironment && widget.mapBuilder == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _mapController.move(
          LatLng(widget.centerLatitude, widget.centerLongitude),
          widget.zoom,
        );
      });
    }
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _fetchUserLocation() async {
    if (!mounted) return;
    setState(() => _locating = true);
    try {
      final result = await widget.locationService.resolveCurrentLocation(
        timeLimit: const Duration(seconds: 6),
        requestPermissionIfNeeded: false,
      );
      if (mounted) {
        setState(() {
          _userPosition = result.position;
          _locating = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _locating = false);
    }
  }

  List<SmartAidMapMarker> get _filteredMarkers => widget.markers
      .where((m) {
        final kind = m.effectiveKind;
        if (_filterCriticalOnly &&
            kind == SmartAidMarkerKind.incident &&
            m.priority != EmergencyMarkerPriority.critical) {
          return false;
        }
        if (!_showResponders && kind == SmartAidMarkerKind.responder) {
          return false;
        }
        if (!_showHospitals && kind == SmartAidMarkerKind.hospital) {
          return false;
        }
        if (!_showAeds && kind == SmartAidMarkerKind.aed) {
          return false;
        }
        if (!_showAmbulances && kind == SmartAidMarkerKind.ambulance) {
          return false;
        }
        return true;
      })
      .toList(growable: false);

  void _handleMarkerTap(SmartAidMapMarker marker) {
    if (marker.onTap != null) {
      marker.onTap!();
      return;
    }
    _showMarkerSheet(marker);
  }

  void _showMarkerSheet(SmartAidMapMarker marker) {
    if (widget.onMarkerSelected != null) {
      widget.onMarkerSelected!(marker);
      return;
    }
    final kind = marker.effectiveKind;
    final accent = kind.defaultColor(marker.priority);
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final isAr = AppLocalizations.of(context).isArabic;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        kind == SmartAidMarkerKind.incident
                            ? Icons.emergency_rounded
                            : kind.icon,
                        color: accent,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            marker.title,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (marker.subtitle != null) ...[
                            const SizedBox(height: 3),
                            Text(
                              marker.subtitle!,
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppTheme.textMuted,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    StatusPill(
                      label:
                          marker.badgeText ??
                          marker.priority.name.toUpperCase(),
                      color: accent,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  '${isAr ? 'الإحداثيات' : 'Coordinates'}: ${marker.latitude.toStringAsFixed(4)}, ${marker.longitude.toStringAsFixed(4)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textMuted,
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.check_rounded),
                    label: Text(isAr ? 'إغلاق' : 'Dismiss'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.navy,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  int get _activeFilterCount {
    var count = 0;
    if (_filterCriticalOnly) count++;
    if (!_showResponders) count++;
    if (!_showHospitals) count++;
    if (!_showAeds) count++;
    if (!_showAmbulances) count++;
    return count;
  }

  void _showFilterSheet() {
    final hasAeds = widget.markers.any(
      (m) => m.effectiveKind == SmartAidMarkerKind.aed,
    );
    final hasAmbulances = widget.markers.any(
      (m) => m.effectiveKind == SmartAidMarkerKind.ambulance,
    );
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final isAr = AppLocalizations.of(context).isArabic;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isAr ? 'تصفية بيانات الخريطة' : 'Map Layers & Filters',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 14),
                  SwitchListTile(
                    title: Text(
                      isAr ? 'الحالات الحرجة فقط' : 'Critical Incidents Only',
                    ),
                    subtitle: Text(
                      isAr
                          ? 'إظهار البلاغات ذات الأولوية القصوى'
                          : 'Filter out standard priority calls',
                    ),
                    value: _filterCriticalOnly,
                    activeThumbColor: AppTheme.emergencyRed,
                    onChanged: (value) {
                      setSheetState(() => _filterCriticalOnly = value);
                      setState(() => _filterCriticalOnly = value);
                    },
                  ),
                  SwitchListTile(
                    title: Text(
                      isAr
                          ? 'عرض مركبات الإسعاف والمتطوعين'
                          : 'Show Responders',
                    ),
                    subtitle: Text(
                      isAr
                          ? 'تتبع أماكن المستجيبين المتجهين للموقع'
                          : 'Display volunteer and responder locations',
                    ),
                    value: _showResponders,
                    activeThumbColor: AppTheme.blue,
                    onChanged: (value) {
                      setSheetState(() => _showResponders = value);
                      setState(() => _showResponders = value);
                    },
                  ),
                  SwitchListTile(
                    title: Text(
                      isAr ? 'عرض المستشفيات المعتمدة' : 'Show Hospitals',
                    ),
                    subtitle: Text(
                      isAr
                          ? 'مراكز الطوارئ المعتمدة من المنظومة'
                          : 'Display verified trauma centres',
                    ),
                    value: _showHospitals,
                    activeThumbColor: AppTheme.success,
                    onChanged: (value) {
                      setSheetState(() => _showHospitals = value);
                      setState(() => _showHospitals = value);
                    },
                  ),
                  if (hasAeds)
                    SwitchListTile(
                      title: Text(
                        isAr ? 'عرض أجهزة الصدمات (AED)' : 'Show AED Devices',
                      ),
                      value: _showAeds,
                      activeThumbColor: const Color(0xFFD97706),
                      onChanged: (value) {
                        setSheetState(() => _showAeds = value);
                        setState(() => _showAeds = value);
                      },
                    ),
                  if (hasAmbulances)
                    SwitchListTile(
                      title: Text(
                        isAr ? 'عرض سيارات الإسعاف' : 'Show Ambulances',
                      ),
                      value: _showAmbulances,
                      activeThumbColor: const Color(0xFF7C3AED),
                      onChanged: (value) {
                        setSheetState(() => _showAmbulances = value);
                        setState(() => _showAmbulances = value);
                      },
                    ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.navy,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(isAr ? 'تطبيق' : 'Apply Filters'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SizedBox(
      height: widget.height,
      child: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.border),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.deepNavy.withValues(alpha: 0.06),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: widget.mapBuilder != null
                  ? _buildInjectedMap()
                  : _isTestEnvironment
                  ? _buildHeadlessPlaceholderMap()
                  : _buildOpenStreetMap(),
            ),
          ),
          if (widget.showFilters)
            Positioned(
              top: 10,
              right: 10,
              child: Row(
                children: [
                  if (_locating)
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: const [
                          BoxShadow(color: Colors.black12, blurRadius: 4),
                        ],
                      ),
                      child: const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  const SizedBox(width: 6),
                  Material(
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: const BorderSide(color: AppTheme.border),
                    ),
                    elevation: 2,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: _showFilterSheet,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.filter_list_rounded,
                              size: 16,
                              color: AppTheme.navy,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _activeFilterCount > 0
                                  ? '$_activeFilterCount Active'
                                  : 'Filters',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.navy,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_tileLoadFailed)
            Positioned(
              left: 10,
              right: 10,
              bottom: widget.showPrototypeBanner ? 66 : 34,
              child: Semantics(
                liveRegion: true,
                label: 'Map tiles could not be loaded',
                child: Material(
                  color: AppTheme.deepNavy.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.cloud_off_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                        const SizedBox(width: 7),
                        const Expanded(
                          child: Text(
                            'Map tiles are unavailable. Check your internet connection.',
                            style: TextStyle(color: Colors.white, fontSize: 11),
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            _tileLoadFailed = false;
                            _tileRetryEpoch++;
                          }),
                          child: const Text(
                            'Retry',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (widget.showPrototypeBanner)
            Positioned(
              left: 10,
              bottom: 34,
              right: 10,
              child: IgnorePointer(
                child: Align(
                  alignment: AlignmentDirectional.bottomStart,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.deepNavy.withValues(alpha: 0.78),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      l.text('prototypeMapDisclaimer'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          const Positioned(
            right: 10,
            bottom: 8,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(color: Colors.white),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  child: Text(
                    '© OpenStreetMap contributors',
                    style: TextStyle(fontSize: 10, color: AppTheme.navy),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInjectedMap() => widget.mapBuilder!(
    context,
    initialCenter: LatLng(widget.centerLatitude, widget.centerLongitude),
    initialZoom: widget.zoom,
    markers: _filteredMarkers,
    polylines: widget.polylines,
    showUserLocation: widget.showUserLocation,
  );

  Widget _buildOpenStreetMap() => flutter_map.FlutterMap(
    mapController: _mapController,
    options: flutter_map.MapOptions(
      initialCenter: LatLng(widget.centerLatitude, widget.centerLongitude),
      initialZoom: widget.zoom,
      minZoom: 3,
      maxZoom: 19,
      backgroundColor: const Color(0xFFEAF2FA),
    ),
    children: [
      flutter_map.TileLayer(
        key: ValueKey('osm_tile_layer_$_tileRetryEpoch'),
        urlTemplate: smartAidOsmTileUrl,
        userAgentPackageName: smartAidOsmUserAgentPackageName,
        tileProvider: flutter_map.NetworkTileProvider(
          cachingProvider:
              flutter_map.BuiltInMapCachingProvider.getOrCreateInstance(
                maxCacheSize: 256 * 1024 * 1024,
              ),
        ),
        errorTileCallback: (_, _, _) {
          if (mounted && !_tileLoadFailed) {
            setState(() => _tileLoadFailed = true);
          }
        },
      ),
      if (widget.polylines.isNotEmpty)
        flutter_map.PolylineLayer(
          polylines: [
            for (final route in widget.polylines)
              flutter_map.Polyline(
                points: route.points,
                color: route.color,
                strokeWidth: route.width,
                strokeCap: StrokeCap.round,
                strokeJoin: StrokeJoin.round,
              ),
          ],
        ),
      flutter_map.MarkerLayer(markers: _mapMarkers),
    ],
  );

  List<flutter_map.Marker> get _mapMarkers => [
    for (final marker in _filteredMarkers)
      flutter_map.Marker(
        point: LatLng(marker.latitude, marker.longitude),
        width: 46,
        height: 46,
        alignment: Alignment.topCenter,
        child: _markerWidget(marker),
      ),
    if (_userPosition != null && widget.showUserLocation)
      flutter_map.Marker(
        key: const ValueKey('map_marker_user_location'),
        point: LatLng(_userPosition!.latitude, _userPosition!.longitude),
        width: 24,
        height: 24,
        child: Container(
          decoration: BoxDecoration(
            color: AppTheme.blue,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
          ),
        ),
      ),
  ];

  Widget _markerWidget(SmartAidMapMarker marker) {
    final kind = marker.effectiveKind;
    final color = kind.defaultColor(marker.priority);
    return Semantics(
      button: true,
      label: marker.title,
      child: Tooltip(
        message: marker.title,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('map_marker_${marker.id}'),
            borderRadius: BorderRadius.circular(24),
            onTap: () => _handleMarkerTap(marker),
            child: Center(
              child: Icon(
                kind.icon,
                color: color,
                size: 36,
                shadows: const [Shadow(blurRadius: 4)],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeadlessPlaceholderMap() {
    final visible = _filteredMarkers;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 320.0;
        final height = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : widget.height;
        final spanDeg = 0.04 / math.pow(2.0, (widget.zoom - 13.0).clamp(-3, 4));
        Offset project(double lat, double lon) {
          final dx =
              ((lon - widget.centerLongitude) / spanDeg) * (width * 0.42);
          final dy =
              -((lat - widget.centerLatitude) / spanDeg) * (height * 0.42);
          return Offset(
            (width / 2 + dx).clamp(24.0, math.max(24.0, width - 24.0)),
            (height / 2 + dy).clamp(24.0, math.max(24.0, height - 48.0)),
          );
        }

        return Container(
          color: const Color(0xFFEAF2FA),
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _MapGridPainter())),
              if (widget.polylines.isNotEmpty)
                Positioned.fill(
                  child: CustomPaint(
                    painter: _PolylineOverlayPainter(
                      polylines: widget.polylines,
                      project: project,
                    ),
                  ),
                ),
              Positioned(
                left: 10,
                top: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.border),
                  ),
                  child: Text(
                    'OpenStreetMap test view (${widget.centerLatitude.toStringAsFixed(3)}, ${widget.centerLongitude.toStringAsFixed(3)})',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.navy,
                    ),
                  ),
                ),
              ),
              if (_userPosition != null && widget.showUserLocation)
                Builder(
                  builder: (_) {
                    final pos = project(
                      _userPosition!.latitude,
                      _userPosition!.longitude,
                    );
                    return Positioned(
                      left: pos.dx - 10,
                      top: pos.dy - 10,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: AppTheme.blue,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: const [
                            BoxShadow(color: Colors.black26, blurRadius: 4),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              for (final marker in visible)
                Builder(
                  builder: (_) {
                    final pos = project(marker.latitude, marker.longitude);
                    return Positioned(
                      left: pos.dx - 22,
                      top: pos.dy - 22,
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: _markerWidget(marker),
                      ),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

class _MapGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFFD5E3F2)
      ..strokeWidth = 1;
    const step = 32.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    final roadPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.75)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(0, size.height * 0.45),
      Offset(size.width, size.height * 0.55),
      roadPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.35, 0),
      Offset(size.width * 0.65, size.height),
      roadPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PolylineOverlayPainter extends CustomPainter {
  const _PolylineOverlayPainter({
    required this.polylines,
    required this.project,
  });

  final List<SmartAidMapPolyline> polylines;
  final Offset Function(double lat, double lon) project;

  @override
  void paint(Canvas canvas, Size size) {
    for (final polyline in polylines) {
      if (polyline.points.length < 2) continue;
      final paint = Paint()
        ..color = polyline.color
        ..strokeWidth = polyline.width.clamp(2.0, 8.0)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final path = ui.Path();
      final first = project(
        polyline.points.first.latitude,
        polyline.points.first.longitude,
      );
      path.moveTo(first.dx, first.dy);
      for (var index = 1; index < polyline.points.length; index++) {
        final point = project(
          polyline.points[index].latitude,
          polyline.points[index].longitude,
        );
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PolylineOverlayPainter oldDelegate) =>
      oldDelegate.polylines != polylines;
}
