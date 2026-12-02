import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

  List<SmartAidMapMarker> _buildMarkers(
    BuildContext context,
    MapFeed feed,
    AppLocalizations l,
    bool isEmsAdmin,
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
          onTap: () => showHospitalInfoSheet(context, hosp),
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

    return list;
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
                final markers = _buildMarkers(context, feed, l, isEmsAdmin);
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
