import 'dart:io' show Platform;
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmap;
import '../../core/localization/app_localizations.dart';
import '../../core/location/location_service.dart';
import '../../core/theme/app_theme.dart';
import 'app_widgets.dart';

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

  double get hue => switch (this) {
    critical => gmap.BitmapDescriptor.hueRed,
    high => gmap.BitmapDescriptor.hueOrange,
    standard => gmap.BitmapDescriptor.hueAzure,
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

  double defaultHue(EmergencyMarkerPriority priority) => switch (this) {
    incident => priority.hue,
    responder => gmap.BitmapDescriptor.hueBlue,
    hospital => gmap.BitmapDescriptor.hueGreen,
    aed => gmap.BitmapDescriptor.hueYellow,
    ambulance => gmap.BitmapDescriptor.hueViolet,
    pharmacy => gmap.BitmapDescriptor.hueGreen,
    bloodBank => gmap.BitmapDescriptor.hueRose,
    laboratory => gmap.BitmapDescriptor.hueMagenta,
    medicalProvider => gmap.BitmapDescriptor.hueCyan,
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

/// Optional builder hook allowing tests to inject a custom/fake GoogleMap widget.
typedef GoogleMapWidgetBuilder =
    Widget Function(
      BuildContext context, {
      required gmap.CameraPosition initialCameraPosition,
      required Set<gmap.Marker> markers,
      required Set<gmap.Polyline> polylines,
      required bool myLocationEnabled,
      required void Function(gmap.GoogleMapController controller) onMapCreated,
    });

/// Production map view for Smart Aid powered by the official Google Maps SDK
/// ([gmap.GoogleMap]) on Android, with a pure-Flutter interactive placeholder
/// in headless widget-test environments.
class SmartAidMapView extends StatefulWidget {
  const SmartAidMapView({
    super.key,
    required this.centerLatitude,
    required this.centerLongitude,
    this.zoom = 15.0,
    this.markers = const [],
    this.polylines = const {},
    this.showUserLocation = true,
    this.showFilters = true,
    this.showPrototypeBanner = true,
    this.preferGoogleMaps = true,
    this.height = 230,
    this.onMarkerSelected,
    this.onMapCreated,
    this.mapBuilder,
    this.locationService = const LocationService(),
  });

  final double centerLatitude;
  final double centerLongitude;
  final double zoom;
  final List<SmartAidMapMarker> markers;
  final Set<gmap.Polyline> polylines;
  final bool showUserLocation;
  final bool showFilters;
  final bool showPrototypeBanner;
  final bool preferGoogleMaps;
  final double height;
  final void Function(SmartAidMapMarker marker)? onMarkerSelected;
  final void Function(gmap.GoogleMapController controller)? onMapCreated;
  final GoogleMapWidgetBuilder? mapBuilder;
  final LocationService locationService;

  @override
  State<SmartAidMapView> createState() => _SmartAidMapViewState();
}

class _SmartAidMapViewState extends State<SmartAidMapView> {
  Position? _userPosition;
  bool _locating = false;
  gmap.GoogleMapController? _mapController;

  // Filter state
  bool _filterCriticalOnly = false;
  bool _showResponders = true;
  bool _showHospitals = true;
  bool _showAeds = true;
  bool _showAmbulances = true;

  // Marker diffing cache
  Set<gmap.Marker> _cachedGoogleMarkers = const {};
  String _lastMarkerSignature = '';

  bool get _isTestEnvironment {
    try {
      return !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  bool get _shouldUseGoogleMaps =>
      widget.mapBuilder != null ||
      (widget.preferGoogleMaps && !_isTestEnvironment);

  @override
  void initState() {
    super.initState();
    _rebuildGoogleMarkersIfNeeded();
    if (widget.showUserLocation && !_isTestEnvironment) {
      _fetchUserLocation();
    }
  }

  @override
  void didUpdateWidget(covariant SmartAidMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _rebuildGoogleMarkersIfNeeded();

    final cameraChanged =
        (oldWidget.centerLatitude - widget.centerLatitude).abs() > 1e-6 ||
        (oldWidget.centerLongitude - widget.centerLongitude).abs() > 1e-6 ||
        (oldWidget.zoom - widget.zoom).abs() > 1e-4;
    if (cameraChanged && _mapController != null) {
      _mapController!.animateCamera(
        gmap.CameraUpdate.newLatLngZoom(
          gmap.LatLng(widget.centerLatitude, widget.centerLongitude),
          widget.zoom,
        ),
      );
    }
  }

  @override
  void dispose() {
    _mapController?.dispose();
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
          _rebuildGoogleMarkersIfNeeded();
        });
      }
    } catch (_) {
      if (mounted) setState(() => _locating = false);
    }
  }

  List<SmartAidMapMarker> get _filteredMarkers {
    return widget.markers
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
  }

  void _rebuildGoogleMarkersIfNeeded() {
    final visible = _filteredMarkers;
    final buffer = StringBuffer();
    for (final m in visible) {
      buffer
        ..write(m.id)
        ..write('|')
        ..write(m.latitude.toStringAsFixed(6))
        ..write('|')
        ..write(m.longitude.toStringAsFixed(6))
        ..write('|')
        ..write(m.title)
        ..write('|')
        ..write(m.subtitle ?? '')
        ..write('|')
        ..write(m.effectiveKind.index)
        ..write('|')
        ..write(m.priority.index)
        ..write(';');
    }
    if (_userPosition != null && widget.showUserLocation) {
      buffer
        ..write('user|')
        ..write(_userPosition!.latitude.toStringAsFixed(6))
        ..write('|')
        ..write(_userPosition!.longitude.toStringAsFixed(6));
    }

    final sig = buffer.toString();
    if (sig == _lastMarkerSignature) return;
    _lastMarkerSignature = sig;

    final markers = <gmap.Marker>{};
    for (final m in visible) {
      final kind = m.effectiveKind;
      markers.add(
        gmap.Marker(
          markerId: gmap.MarkerId(m.id),
          position: gmap.LatLng(m.latitude, m.longitude),
          icon: gmap.BitmapDescriptor.defaultMarkerWithHue(
            kind.defaultHue(m.priority),
          ),
          infoWindow: gmap.InfoWindow(
            title: m.title,
            snippet: m.subtitle,
            onTap: () => _handleMarkerTap(m),
          ),
          onTap: () => _handleMarkerTap(m),
        ),
      );
    }

    if (_userPosition != null && widget.showUserLocation) {
      markers.add(
        gmap.Marker(
          markerId: const gmap.MarkerId('user_location'),
          position: gmap.LatLng(
            _userPosition!.latitude,
            _userPosition!.longitude,
          ),
          icon: gmap.BitmapDescriptor.defaultMarkerWithHue(
            gmap.BitmapDescriptor.hueCyan,
          ),
          infoWindow: const gmap.InfoWindow(title: 'My Location'),
        ),
      );
    }

    _cachedGoogleMarkers = markers;
  }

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
      builder: (ctx) {
        return StatefulBuilder(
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
                      onChanged: (val) {
                        setSheetState(() => _filterCriticalOnly = val);
                        setState(() {
                          _filterCriticalOnly = val;
                          _rebuildGoogleMarkersIfNeeded();
                        });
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
                      onChanged: (val) {
                        setSheetState(() => _showResponders = val);
                        setState(() {
                          _showResponders = val;
                          _rebuildGoogleMarkersIfNeeded();
                        });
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
                      onChanged: (val) {
                        setSheetState(() => _showHospitals = val);
                        setState(() {
                          _showHospitals = val;
                          _rebuildGoogleMarkersIfNeeded();
                        });
                      },
                    ),
                    if (hasAeds)
                      SwitchListTile(
                        title: Text(
                          isAr ? 'عرض أجهزة الصدمات (AED)' : 'Show AED Devices',
                        ),
                        value: _showAeds,
                        activeThumbColor: const Color(0xFFD97706),
                        onChanged: (val) {
                          setSheetState(() => _showAeds = val);
                          setState(() {
                            _showAeds = val;
                            _rebuildGoogleMarkersIfNeeded();
                          });
                        },
                      ),
                    if (hasAmbulances)
                      SwitchListTile(
                        title: Text(
                          isAr ? 'عرض سيارات الإسعاف' : 'Show Ambulances',
                        ),
                        value: _showAmbulances,
                        activeThumbColor: const Color(0xFF7C3AED),
                        onChanged: (val) {
                          setSheetState(() => _showAmbulances = val);
                          setState(() {
                            _showAmbulances = val;
                            _rebuildGoogleMarkersIfNeeded();
                          });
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
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final activeFilters = _activeFilterCount;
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
              child: _shouldUseGoogleMaps
                  ? _buildGoogleMap()
                  : _buildHeadlessPlaceholderMap(),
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
                              activeFilters > 0
                                  ? '$activeFilters Active'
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
          if (widget.showPrototypeBanner)
            Positioned(
              left: 10,
              bottom: 10,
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
        ],
      ),
    );
  }

  Widget _buildGoogleMap() {
    _rebuildGoogleMarkersIfNeeded();
    final initialCam = gmap.CameraPosition(
      target: gmap.LatLng(widget.centerLatitude, widget.centerLongitude),
      zoom: widget.zoom,
    );
    void handleCreated(gmap.GoogleMapController controller) {
      _mapController = controller;
      widget.onMapCreated?.call(controller);
    }

    if (widget.mapBuilder != null) {
      return widget.mapBuilder!(
        context,
        initialCameraPosition: initialCam,
        markers: _cachedGoogleMarkers,
        polylines: widget.polylines,
        myLocationEnabled: widget.showUserLocation,
        onMapCreated: handleCreated,
      );
    }

    return gmap.GoogleMap(
      initialCameraPosition: initialCam,
      markers: _cachedGoogleMarkers,
      polylines: widget.polylines,
      myLocationEnabled: widget.showUserLocation,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: true,
      onMapCreated: handleCreated,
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
                    'Google Maps (${widget.centerLatitude.toStringAsFixed(3)}, ${widget.centerLongitude.toStringAsFixed(3)})',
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
              for (final m in visible)
                Builder(
                  builder: (_) {
                    final pos = project(m.latitude, m.longitude);
                    final kind = m.effectiveKind;
                    final color = kind.defaultColor(m.priority);
                    return Positioned(
                      left: pos.dx - 22,
                      top: pos.dy - 22,
                      child: Semantics(
                        button: true,
                        label: m.title,
                        child: Tooltip(
                          message: m.title,
                          child: InkWell(
                            key: ValueKey('map_marker_${m.id}'),
                            borderRadius: BorderRadius.circular(24),
                            onTap: () => _handleMarkerTap(m),
                            child: SizedBox(
                              width: 44,
                              height: 44,
                              child: Icon(kind.icon, color: color, size: 36),
                            ),
                          ),
                        ),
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

  final Set<gmap.Polyline> polylines;
  final Offset Function(double lat, double lon) project;

  @override
  void paint(Canvas canvas, Size size) {
    for (final polyline in polylines) {
      if (polyline.points.length < 2) continue;
      final paint = Paint()
        ..color = polyline.color
        ..strokeWidth = polyline.width.toDouble().clamp(2.0, 8.0)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final path = Path();
      final first = project(
        polyline.points.first.latitude,
        polyline.points.first.longitude,
      );
      path.moveTo(first.dx, first.dy);
      for (var i = 1; i < polyline.points.length; i++) {
        final pt = project(
          polyline.points[i].latitude,
          polyline.points[i].longitude,
        );
        path.lineTo(pt.dx, pt.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PolylineOverlayPainter oldDelegate) =>
      oldDelegate.polylines != polylines;
}
