import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmap;
import '../../core/localization/app_localizations.dart';
import '../../core/location/location_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_widgets.dart';
import '../../shared/widgets/smart_aid_map_view.dart';
import '../auth/auth_controller.dart';
import '../emergency/emergency_presenter.dart';
import 'map_controller.dart';
import 'map_filter_sheet.dart';
import 'map_info_sheets.dart';
import 'map_models.dart';

class LiveMapPage extends ConsumerStatefulWidget {
  const LiveMapPage({
    super.key,
    this.initialFocusLat,
    this.initialFocusLon,
    this.initialFocusLabel,
    this.initialShowHospitals,
    this.initialShowAeds,
    this.initialShowAmbulances,
    this.initialShowIncidents,
    this.initialShowResponders,
    this.mapBuilder,
  });

  final double? initialFocusLat;
  final double? initialFocusLon;
  final String? initialFocusLabel;
  final bool? initialShowHospitals;
  final bool? initialShowAeds;
  final bool? initialShowAmbulances;
  final bool? initialShowIncidents;
  final bool? initialShowResponders;
  final GoogleMapWidgetBuilder? mapBuilder;

  @override
  ConsumerState<LiveMapPage> createState() => _LiveMapPageState();
}

class _LiveMapPageState extends ConsumerState<LiveMapPage> {
  double? _centerLat;
  double? _centerLon;
  double _zoom = 13.5;
  MapRouteResult? _activeRoute;
  String? _activeRouteTarget;
  bool _showLegend = false;

  @override
  void initState() {
    super.initState();
    _centerLat = widget.initialFocusLat;
    _centerLon = widget.initialFocusLon;
    if (_centerLat != null && _centerLon != null) {
      _zoom = 15.5;
    }

    if (widget.initialShowHospitals != null ||
        widget.initialShowAeds != null ||
        widget.initialShowAmbulances != null ||
        widget.initialShowIncidents != null ||
        widget.initialShowResponders != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ctrl = ref.read(liveMapControllerProvider.notifier);
        final current = ref.read(liveMapControllerProvider).filter;
        ctrl.applyFilter(
          current.copyWith(
            includeHospitals:
                widget.initialShowHospitals ?? current.includeHospitals,
            includeAeds: widget.initialShowAeds ?? current.includeAeds,
            includeAmbulances:
                widget.initialShowAmbulances ?? current.includeAmbulances,
            includeIncidents:
                widget.initialShowIncidents ?? current.includeIncidents,
            includeResponders:
                widget.initialShowResponders ?? current.includeResponders,
          ),
          immediate: true,
        );
      });
    }
  }

  bool _canViewAmbulances(List<String> roles, String? feedScope) {
    if (feedScope == 'EMS_ADMIN' ||
        feedScope == 'VOLUNTEER' ||
        feedScope == 'HOSPITAL') {
      return true;
    }
    if (feedScope == 'USER' || feedScope == 'HEALTHCARE') {
      return false;
    }
    final upper = roles.map((r) => r.toUpperCase()).toSet();
    return upper.contains('EMS') ||
        upper.contains('ADMIN') ||
        upper.contains('VOLUNTEER') ||
        upper.contains('HOSPITAL');
  }

  bool _isEmsOrAdmin(List<String> roles, String? feedScope) {
    if (feedScope == 'EMS_ADMIN') return true;
    final upper = roles.map((r) => r.toUpperCase()).toSet();
    return upper.contains('EMS') || upper.contains('ADMIN');
  }

  Future<void> _recenterOnUser() async {
    final result = await ref
        .read(userLocationProvider.notifier)
        .refreshLocation(requestPermission: true);
    if (!mounted) return;
    final l = AppLocalizations.of(context);
    if (result.hasPosition) {
      final pos = result.position!;
      setState(() {
        _centerLat = pos.latitude;
        _centerLon = pos.longitude;
        _zoom = 15.0;
      });
      ref
          .read(liveMapControllerProvider.notifier)
          .updateUserCenter(pos.latitude, pos.longitude, refreshFeed: true);
    } else {
      final msg = switch (result.status) {
        LocationStatus.serviceDisabled => l.text('gpsDisabled'),
        LocationStatus.permissionDenied => l.text('permissionDenied'),
        LocationStatus.permissionDeniedForever => l.text(
          'permissionDeniedForever',
        ),
        _ => l.text('locationUnavailable'),
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _routeTo(
    double destLat,
    double destLon,
    String targetLabel,
    MapFeed? feed,
    LocationResult? loc,
  ) async {
    final l = AppLocalizations.of(context);
    final origin = _resolveMapCenter(feed, loc);
    try {
      final result = await ref
          .read(mapRepositoryProvider)
          .fetchRoute(
            fromLat: origin.$1,
            fromLon: origin.$2,
            toLat: destLat,
            toLon: destLon,
          );
      if (!mounted) return;
      setState(() {
        _activeRoute = result;
        _activeRouteTarget = targetLabel;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l.text('networkError'))));
    }
  }

  List<SmartAidMapMarker> _buildMarkers(
    BuildContext context,
    MapFeed feed,
    AppLocalizations l,
    bool isEmsAdmin,
    LocationResult? loc,
  ) {
    final list = <SmartAidMapMarker>[];

    for (final inc in feed.incidents) {
      final prio = switch (inc.priority.toUpperCase()) {
        'CRITICAL' => EmergencyMarkerPriority.critical,
        'HIGH' => EmergencyMarkerPriority.high,
        _ => EmergencyMarkerPriority.standard,
      };
      list.add(
        SmartAidMapMarker(
          id: 'inc_${inc.id}',
          latitude: inc.latitude,
          longitude: inc.longitude,
          title: emergencyTypeLabel(l, inc.emergencyType),
          subtitle: incidentStatusLabel(l, inc.status),
          priority: prio,
          kind: SmartAidMarkerKind.incident,
          badgeText: inc.priority,
          onTap: () =>
              showIncidentInfoSheet(context, inc, canOpenSmartEr: isEmsAdmin),
        ),
      );
    }

    for (final resp in feed.responders) {
      list.add(
        SmartAidMapMarker(
          id: 'resp_${resp.volunteerId}',
          latitude: resp.latitude,
          longitude: resp.longitude,
          title: resp.displayName,
          subtitle: resp.taskType ?? l.text('available'),
          kind: SmartAidMarkerKind.responder,
          isResponder: true,
          badgeText: resp.available
              ? l.text('available')
              : l.text('activeMission'),
          onTap: () => showResponderInfoSheet(context, resp),
        ),
      );
    }

    for (final hosp in feed.hospitals) {
      list.add(
        SmartAidMapMarker(
          id: 'hosp_${hosp.id}',
          latitude: hosp.latitude,
          longitude: hosp.longitude,
          title: hosp.name,
          subtitle: hosp.estimatedCongestion != null
              ? '${l.text('congestionLevel')}: ${hosp.estimatedCongestion}%'
              : null,
          kind: SmartAidMarkerKind.hospital,
          isHospital: true,
          badgeText: hosp.sandboxData ? 'DEMO' : l.text('verified'),
          onTap: () => showHospitalInfoSheet(
            context,
            hosp,
            onRouteHere: () =>
                _routeTo(hosp.latitude, hosp.longitude, hosp.name, feed, loc),
          ),
        ),
      );
    }

    for (final aed in feed.aeds) {
      list.add(
        SmartAidMapMarker(
          id: 'aed_${aed.id}',
          latitude: aed.latitude,
          longitude: aed.longitude,
          title: aed.label,
          subtitle: aed.availabilityStatus,
          kind: SmartAidMarkerKind.aed,
          badgeText: 'AED',
          onTap: () => showAedInfoSheet(context, aed),
        ),
      );
    }

    for (final amb in feed.ambulances) {
      if (amb.latitude == null || amb.longitude == null) continue;
      list.add(
        SmartAidMapMarker(
          id: 'amb_${amb.id}',
          latitude: amb.latitude!,
          longitude: amb.longitude!,
          title: amb.callSign,
          subtitle: amb.status,
          kind: SmartAidMarkerKind.ambulance,
          badgeText: amb.status,
          onTap: () => showAmbulanceInfoSheet(context, amb),
        ),
      );
    }

    for (final ph in feed.pharmacies) {
      list.add(
        SmartAidMapMarker(
          id: 'pharm_${ph.id}',
          latitude: ph.latitude,
          longitude: ph.longitude,
          title: ph.name,
          subtitle: ph.address,
          kind: SmartAidMarkerKind.pharmacy,
          badgeText: ph.emergencySuppliesAvailable ? 'KIT' : null,
          onTap: () => showPharmacyInfoSheet(
            context,
            ph,
            onRouteHere: () =>
                _routeTo(ph.latitude, ph.longitude, ph.name, feed, loc),
          ),
        ),
      );
    }

    for (final bb in feed.bloodBanks) {
      list.add(
        SmartAidMapMarker(
          id: 'bb_${bb.id}',
          latitude: bb.latitude,
          longitude: bb.longitude,
          title: bb.name,
          subtitle: bb.address,
          kind: SmartAidMarkerKind.bloodBank,
          onTap: () => showBloodBankInfoSheet(
            context,
            bb,
            onRouteHere: () =>
                _routeTo(bb.latitude, bb.longitude, bb.name, feed, loc),
          ),
        ),
      );
    }

    for (final lab in feed.laboratories) {
      list.add(
        SmartAidMapMarker(
          id: 'lab_${lab.id}',
          latitude: lab.latitude,
          longitude: lab.longitude,
          title: lab.name,
          subtitle: lab.address,
          kind: SmartAidMarkerKind.laboratory,
          onTap: () => showLaboratoryInfoSheet(
            context,
            lab,
            onRouteHere: () =>
                _routeTo(lab.latitude, lab.longitude, lab.name, feed, loc),
          ),
        ),
      );
    }

    for (final prov in feed.medicalProviders) {
      list.add(
        SmartAidMapMarker(
          id: 'prov_${prov.id}',
          latitude: prov.latitude,
          longitude: prov.longitude,
          title: prov.name,
          subtitle: prov.specialty ?? prov.providerType,
          kind: SmartAidMarkerKind.medicalProvider,
          onTap: () => showProviderInfoSheet(
            context,
            prov,
            onRouteHere: () =>
                _routeTo(prov.latitude, prov.longitude, prov.name, feed, loc),
          ),
        ),
      );
    }

    return list;
  }

  Set<gmap.Polyline> _buildPolylines(MapFeed feed, MapFilterState filter) {
    final set = <gmap.Polyline>{};
    if (filter.includeRoutes) {
      for (var i = 0; i < feed.routes.length; i++) {
        final route = feed.routes[i];
        if (route.coordinates.length < 2) continue;
        set.add(
          gmap.Polyline(
            polylineId: gmap.PolylineId('feed_route_${route.incidentId}_$i'),
            color: route.routeType == 'AMBULANCE_TO_INCIDENT'
                ? const Color(0xFF7C3AED)
                : AppTheme.blue,
            width: 4,
            points: route.coordinates
                .map((c) => gmap.LatLng(c.latitude, c.longitude))
                .toList(),
          ),
        );
      }
    }
    if (_activeRoute != null && _activeRoute!.coordinates.length >= 2) {
      set.add(
        gmap.Polyline(
          polylineId: const gmap.PolylineId('selected_route'),
          color: AppTheme.emergencyRed,
          width: 5,
          points: _activeRoute!.coordinates
              .map((c) => gmap.LatLng(c.latitude, c.longitude))
              .toList(),
        ),
      );
    }
    return set;
  }

  (double, double) _resolveMapCenter(MapFeed? feed, LocationResult? loc) {
    if (_centerLat != null && _centerLon != null) {
      return (_centerLat!, _centerLon!);
    }
    if (loc != null && loc.hasPosition) {
      return (loc.position!.latitude, loc.position!.longitude);
    }
    if (feed != null) {
      if (feed.incidents.isNotEmpty) {
        return (feed.incidents.first.latitude, feed.incidents.first.longitude);
      }
      if (feed.hospitals.isNotEmpty) {
        return (feed.hospitals.first.latitude, feed.hospitals.first.longitude);
      }
      if (feed.responders.isNotEmpty) {
        return (
          feed.responders.first.latitude,
          feed.responders.first.longitude,
        );
      }
      if (feed.aeds.isNotEmpty) {
        return (feed.aeds.first.latitude, feed.aeds.first.longitude);
      }
    }
    return (30.0444, 31.2357);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mapState = ref.watch(liveMapControllerProvider);
    final session = ref.watch(sessionControllerProvider).value;
    final locAsync = ref.watch(userLocationProvider);
    final roles = session?.roles ?? const <String>[];
    final feedValue = mapState.feed.value;
    final canAmbulances = _canViewAmbulances(roles, feedValue?.roleScope);
    final isEmsAdmin = _isEmsOrAdmin(roles, feedValue?.roleScope);
    final filter = mapState.filter;

    void openFilterSheet() {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        builder: (_) => MapFilterSheet(
          initialFilter: filter,
          canViewAmbulances: canAmbulances,
          hasUserLocation:
              locAsync.value?.hasPosition == true ||
              (mapState.userLat != null && mapState.userLon != null),
          onApply: (next) {
            ref.read(liveMapControllerProvider.notifier).applyFilter(next);
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.initialFocusLabel ?? l.text('liveMap')),
        actions: [
          IconButton(
            onPressed: () => setState(() => _showLegend = !_showLegend),
            icon: Icon(_showLegend ? Icons.layers_clear : Icons.layers_outlined),
            tooltip: l.text('mapLegend'),
          ),
          IconButton(
            onPressed: openFilterSheet,
            icon: const Icon(Icons.tune_rounded),
            tooltip: l.text('mapFilters'),
          ),
          IconButton(
            onPressed: () =>
                ref.read(liveMapControllerProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh_rounded),
            tooltip: l.text('refresh'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.small(
        onPressed: _recenterOnUser,
        backgroundColor: Colors.white,
        foregroundColor: AppTheme.navy,
        tooltip: l.text('recenter'),
        child: const Icon(Icons.my_location_rounded),
      ),
      body: Column(
        children: [
          // R5 Safety-Aware Prototype Banner
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            color: AppTheme.sky,
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: AppTheme.navyBlue,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    feedValue?.prototypeDisclaimer ??
                        l.text('prototypeMapDisclaimer'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.navyBlue,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Quick Layer Chips Bar
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: [
                _LayerChip(
                  label: l.text('showIncidents'),
                  icon: Icons.emergency_rounded,
                  selected: filter.includeIncidents,
                  color: AppTheme.emergencyRed,
                  onTap: () => ref
                      .read(liveMapControllerProvider.notifier)
                      .applyFilter(
                        filter.copyWith(
                          includeIncidents: !filter.includeIncidents,
                        ),
                      ),
                ),
                const SizedBox(width: 8),
                _LayerChip(
                  label: l.text('showResponders'),
                  icon: Icons.directions_car_rounded,
                  selected: filter.includeResponders,
                  color: AppTheme.blue,
                  onTap: () => ref
                      .read(liveMapControllerProvider.notifier)
                      .applyFilter(
                        filter.copyWith(
                          includeResponders: !filter.includeResponders,
                        ),
                      ),
                ),
                const SizedBox(width: 8),
                _LayerChip(
                  label: l.text('showHospitals'),
                  icon: Icons.local_hospital_rounded,
                  selected: filter.includeHospitals,
                  color: AppTheme.success,
                  onTap: () => ref
                      .read(liveMapControllerProvider.notifier)
                      .applyFilter(
                        filter.copyWith(
                          includeHospitals: !filter.includeHospitals,
                        ),
                      ),
                ),
                const SizedBox(width: 8),
                _LayerChip(
                  label: l.text('showAeds'),
                  icon: Icons.bolt_rounded,
                  selected: filter.includeAeds,
                  color: const Color(0xFFD97706),
                  onTap: () => ref
                      .read(liveMapControllerProvider.notifier)
                      .applyFilter(
                        filter.copyWith(includeAeds: !filter.includeAeds),
                      ),
                ),
                if (canAmbulances) ...[
                  const SizedBox(width: 8),
                  _LayerChip(
                    label: l.text('showAmbulances'),
                    icon: Icons.airport_shuttle_rounded,
                    selected: filter.includeAmbulances,
                    color: const Color(0xFF7C3AED),
                    onTap: () => ref
                        .read(liveMapControllerProvider.notifier)
                        .applyFilter(
                          filter.copyWith(
                            includeAmbulances: !filter.includeAmbulances,
                          ),
                        ),
                  ),
                ],
                const SizedBox(width: 8),
                _LayerChip(
                  label: l.text('showPharmacies'),
                  icon: Icons.local_pharmacy_rounded,
                  selected: filter.includePharmacies,
                  color: const Color(0xFF059669),
                  onTap: () => ref
                      .read(liveMapControllerProvider.notifier)
                      .applyFilter(
                        filter.copyWith(
                          includePharmacies: !filter.includePharmacies,
                        ),
                      ),
                ),
                const SizedBox(width: 8),
                _LayerChip(
                  label: l.text('showBloodBanks'),
                  icon: Icons.bloodtype_rounded,
                  selected: filter.includeBloodBanks,
                  color: const Color(0xFFB91C1C),
                  onTap: () => ref
                      .read(liveMapControllerProvider.notifier)
                      .applyFilter(
                        filter.copyWith(
                          includeBloodBanks: !filter.includeBloodBanks,
                        ),
                      ),
                ),
                const SizedBox(width: 8),
                _LayerChip(
                  label: l.text('showLaboratories'),
                  icon: Icons.science_rounded,
                  selected: filter.includeLaboratories,
                  color: const Color(0xFF6D28D9),
                  onTap: () => ref
                      .read(liveMapControllerProvider.notifier)
                      .applyFilter(
                        filter.copyWith(
                          includeLaboratories: !filter.includeLaboratories,
                        ),
                      ),
                ),
                const SizedBox(width: 8),
                _LayerChip(
                  label: l.text('showProviders'),
                  icon: Icons.medical_services_rounded,
                  selected: filter.includeProviders,
                  color: const Color(0xFF0F766E),
                  onTap: () => ref
                      .read(liveMapControllerProvider.notifier)
                      .applyFilter(
                        filter.copyWith(
                          includeProviders: !filter.includeProviders,
                        ),
                      ),
                ),
                const SizedBox(width: 8),
                _LayerChip(
                  label: l.text('showRoutes'),
                  icon: Icons.alt_route_rounded,
                  selected: filter.includeRoutes,
                  color: AppTheme.navy,
                  onTap: () => ref
                      .read(liveMapControllerProvider.notifier)
                      .applyFilter(
                        filter.copyWith(includeRoutes: !filter.includeRoutes),
                      ),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  avatar: const Icon(Icons.filter_list_rounded, size: 16),
                  label: Text(
                    filter.activeFilterCount > 0
                        ? '${l.text('mapFilters')} (${filter.activeFilterCount})'
                        : l.text('mapFilters'),
                    style: const TextStyle(fontSize: 12),
                  ),
                  onPressed: openFilterSheet,
                ),
              ],
            ),
          ),
          if (locAsync.value != null &&
              (locAsync.value!.isPermissionDenied ||
                  locAsync.value!.isServiceDisabled))
            Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.softWarning,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppTheme.warning.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.location_off_rounded,
                    size: 16,
                    color: AppTheme.warning,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      locAsync.value!.isServiceDisabled
                          ? l.text('gpsDisabled')
                          : l.text('permissionDenied'),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.warning,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _recenterOnUser,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 30),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(l.text('retry')),
                  ),
                ],
              ),
            ),
          if (_activeRoute != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.blue.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.alt_route_rounded,
                    color: AppTheme.emergencyRed,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_activeRouteTarget ?? l.text('routeDetails')} • ${(_activeRoute!.distanceMeters / 1000).toStringAsFixed(1)} ${l.text('kilometers')} • ${_activeRoute!.estimatedMinutes} ${l.text('minutes')}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.navy,
                          ),
                        ),
                        Text(
                          _activeRoute!.providerMode == 'OSRM_PUBLIC'
                              ? l.text('routeProviderOsrm')
                              : l.text('routeProviderFallback'),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: l.text('clearRoute'),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(() {
                      _activeRoute = null;
                      _activeRouteTarget = null;
                    }),
                  ),
                ],
              ),
            ),
          if (_showLegend)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.border),
              ),
              child: Wrap(
                spacing: 10,
                runSpacing: 6,
                children: [
                  _LegendEntry(
                    color: AppTheme.emergencyRed,
                    icon: Icons.location_on,
                    label: l.text('showIncidents'),
                  ),
                  _LegendEntry(
                    color: AppTheme.blue,
                    icon: Icons.directions_car_rounded,
                    label: l.text('showResponders'),
                  ),
                  _LegendEntry(
                    color: AppTheme.success,
                    icon: Icons.local_hospital_rounded,
                    label: l.text('showHospitals'),
                  ),
                  _LegendEntry(
                    color: const Color(0xFFD97706),
                    icon: Icons.bolt_rounded,
                    label: l.text('showAeds'),
                  ),
                  _LegendEntry(
                    color: const Color(0xFF059669),
                    icon: Icons.local_pharmacy_rounded,
                    label: l.text('showPharmacies'),
                  ),
                  _LegendEntry(
                    color: const Color(0xFFB91C1C),
                    icon: Icons.bloodtype_rounded,
                    label: l.text('showBloodBanks'),
                  ),
                  _LegendEntry(
                    color: const Color(0xFF6D28D9),
                    icon: Icons.science_rounded,
                    label: l.text('showLaboratories'),
                  ),
                  _LegendEntry(
                    color: const Color(0xFF0F766E),
                    icon: Icons.medical_services_rounded,
                    label: l.text('showProviders'),
                  ),
                ],
              ),
            ),
          // Map Viewport
          Expanded(
            child: mapState.feed.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Padding(
                padding: const EdgeInsets.all(20),
                child: PageFailure(
                  title: l.text('liveMap'),
                  message: l.text('networkError'),
                  retryLabel: l.text('retry'),
                  onRetry: () =>
                      ref.read(liveMapControllerProvider.notifier).refresh(),
                ),
              ),
              data: (feed) {
                final markers = _buildMarkers(
                  context,
                  feed,
                  l,
                  isEmsAdmin,
                  locAsync.value,
                );
                final polylines = _buildPolylines(feed, filter);
                final (cLat, cLon) = _resolveMapCenter(feed, locAsync.value);
                return LayoutBuilder(
                  builder: (context, constraints) => Stack(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                        child: SmartAidMapView(
                          centerLatitude: cLat,
                          centerLongitude: cLon,
                          zoom: _zoom,
                          height: constraints.maxHeight - 16,
                          markers: markers,
                          polylines: polylines,
                          showFilters: false,
                          showPrototypeBanner: false,
                          showUserLocation: locAsync.value?.hasPosition == true,
                          mapBuilder: widget.mapBuilder,
                        ),
                      ),
                      if (markers.isEmpty)
                        Center(
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 24),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.94),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppTheme.border),
                            ),
                            child: Text(
                              l.text('noMarkersMatchFilters'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppTheme.navy,
                              ),
                            ),
                          ),
                        ),
                      if (mapState.isRefreshing)
                        const Positioned(
                          top: 12,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendEntry extends StatelessWidget {
  const _LegendEntry({
    required this.color,
    required this.icon,
    required this.label,
  });

  final Color color;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppTheme.navy,
          ),
        ),
      ],
    );
  }
}

class _LayerChip extends StatelessWidget {
  const _LayerChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      avatar: Icon(icon, size: 15, color: selected ? Colors.white : color),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: selected ? Colors.white : AppTheme.navy,
        ),
      ),
      selected: selected,
      selectedColor: color,
      checkmarkColor: Colors.white,
      showCheckmark: false,
      onSelected: (_) => onTap(),
    );
  }
}
