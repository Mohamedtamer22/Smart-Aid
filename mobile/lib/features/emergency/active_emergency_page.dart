import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmap;
import 'package:stomp_dart_client/stomp_dart_client.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/network/api_client.dart';
import '../../core/network/incident_socket.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_widgets.dart';
import '../../shared/widgets/smart_aid_map_view.dart';
import '../incidents/incidents_controller.dart';
import '../map/live_map_page.dart';
import '../map/map_controller.dart';
import '../map/map_models.dart';
import '../resources/resource_controller.dart';
import '../resources/resource_repository.dart';
import 'emergency_presenter.dart';
import 'emergency_repository.dart';
import 'sos_controller.dart';

class ActiveEmergencyPage extends ConsumerStatefulWidget {
  const ActiveEmergencyPage({super.key, required this.incident});
  final EmergencyIncident incident;
  @override
  ConsumerState<ActiveEmergencyPage> createState() =>
      _ActiveEmergencyPageState();
}

class _ActiveEmergencyPageState extends ConsumerState<ActiveEmergencyPage> {
  bool _cancelling = false;
  Timer? _syncTimer;
  StompClient? _stompClient;
  MapRouteResult? _hospitalRoute;
  String? _routedHospitalId;

  bool _canCancelStatus(String status) =>
      status == 'NEW' || status == 'SEARCHING';

  @override
  void initState() {
    super.initState();
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      _startRealtimeSync();
    }
  }

  Future<void> _startRealtimeSync() async {
    _syncTimer = Timer.periodic(
      const Duration(seconds: 6),
      (_) => _refreshIncident(),
    );
    try {
      final token = await ref.read(tokenStoreProvider).readAccess();
      if (!mounted || token == null || token.isEmpty) return;
      _stompClient =
          ref
              .read(incidentSocketProvider)
              .subscribeIncident(
                accessToken: token,
                incidentId: widget.incident.id,
                onUpdate: _refreshIncident,
              )
            ..activate();
    } catch (_) {
      // Periodic polling remains active if WebSocket handshake fails.
    }
  }

  void _refreshIncident() {
    if (!mounted) return;
    ref.invalidate(incidentDetailProvider(widget.incident.id));
    ref.invalidate(myIncidentsProvider);
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _stompClient?.deactivate();
    super.dispose();
  }

  Future<void> _cancel() async {
    final l = AppLocalizations.of(context);
    final approved = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(l.text('confirmationNeeded')),
        content: Text(l.text('cancelEmergencyBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.text('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.emergencyRed,
            ),
            child: Text(l.text('cancelEmergency')),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    setState(() => _cancelling = true);
    try {
      await ref.read(emergencyRepositoryProvider).cancel(widget.incident.id);
      ref.invalidate(myIncidentsProvider);
      ref.invalidate(incidentDetailProvider(widget.incident.id));
      if (mounted) {
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('networkError'))));
      }
    } finally {
      if (mounted) {
        setState(() => _cancelling = false);
      }
    }
  }

  void _maybeFetchHospitalRoute(
    EmergencyIncident incident,
    HospitalResource? hospital,
  ) {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    if (hospital == null || _routedHospitalId == hospital.id) return;
    _routedHospitalId = hospital.id;
    ref
        .read(mapRepositoryProvider)
        .fetchRoute(
          fromLat: incident.latitude,
          fromLon: incident.longitude,
          toLat: hospital.latitude,
          toLon: hospital.longitude,
        )
        .then((route) {
          if (mounted) setState(() => _hospitalRoute = route);
        })
        .catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final details = ref.watch(incidentDetailProvider(widget.incident.id));
    final liveIncident = details.value?.incident ?? widget.incident;
    final canCancel = _canCancelStatus(liveIncident.status);
    final hospitals = liveIncident.assignedHospitalId != null &&
            !Platform.environment.containsKey('FLUTTER_TEST')
        ? ref.watch(verifiedHospitalsProvider).value
        : null;
    HospitalResource? selectedHospital;
    if (hospitals != null && liveIncident.assignedHospitalId != null) {
      for (final h in hospitals) {
        if (h.id == liveIncident.assignedHospitalId) {
          selectedHospital = h;
          break;
        }
      }
    }
    _maybeFetchHospitalRoute(liveIncident, selectedHospital);

    final ambulances = liveIncident.assignedAmbulanceId != null &&
            !Platform.environment.containsKey('FLUTTER_TEST')
        ? ref.watch(ambulancesProvider).value
        : null;
    AmbulanceResource? selectedAmbulance;
    if (ambulances != null && liveIncident.assignedAmbulanceId != null) {
      for (final a in ambulances) {
        if (a.id == liveIncident.assignedAmbulanceId) {
          selectedAmbulance = a;
          break;
        }
      }
    }

    final polylines = <gmap.Polyline>{
      if (_hospitalRoute != null && _hospitalRoute!.coordinates.length >= 2)
        gmap.Polyline(
          polylineId: const gmap.PolylineId('active_hospital_route'),
          color: AppTheme.blue,
          width: 4,
          points: _hospitalRoute!.coordinates
              .map((c) => gmap.LatLng(c.latitude, c.longitude))
              .toList(),
        ),
    };

    final mapMarkers = <SmartAidMapMarker>[
      SmartAidMapMarker(
        id: liveIncident.id,
        latitude: liveIncident.latitude,
        longitude: liveIncident.longitude,
        title: emergencyTypeLabel(l, liveIncident.emergencyType),
        subtitle: incidentStatusLabel(l, liveIncident.status),
        kind: SmartAidMarkerKind.incident,
        badgeText: liveIncident.priority,
        priority: liveIncident.priority == 'CRITICAL'
            ? EmergencyMarkerPriority.critical
            : liveIncident.priority == 'HIGH'
            ? EmergencyMarkerPriority.high
            : EmergencyMarkerPriority.standard,
      ),
      if (selectedHospital != null)
        SmartAidMapMarker(
          id: 'hosp_${selectedHospital.id}',
          latitude: selectedHospital.latitude,
          longitude: selectedHospital.longitude,
          title: selectedHospital.name,
          kind: SmartAidMarkerKind.hospital,
          isHospital: true,
        ),
      if (selectedAmbulance?.latitude != null &&
          selectedAmbulance?.longitude != null)
        SmartAidMapMarker(
          id: 'amb_${selectedAmbulance!.id}',
          latitude: selectedAmbulance.latitude!,
          longitude: selectedAmbulance.longitude!,
          title: selectedAmbulance.callSign,
          subtitle: selectedAmbulance.status,
          kind: SmartAidMarkerKind.ambulance,
        ),
      for (final responder
          in details.value?.responders ?? const <EmergencyResponder>[])
        if (responder.hasCoordinates)
          SmartAidMapMarker(
            id: 'resp_${responder.volunteerId}',
            latitude: responder.latitude!,
            longitude: responder.longitude!,
            title: responder.displayName,
            subtitle: '${responder.status} • ETA ${responder.etaMinutes}m',
            kind: SmartAidMarkerKind.responder,
            isResponder: true,
            badgeText: responder.taskType,
          ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(l.text('emergencyActive')),
        actions: [
          IconButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => LiveMapPage(
                  initialFocusLat: liveIncident.latitude,
                  initialFocusLon: liveIncident.longitude,
                  initialFocusLabel: emergencyTypeLabel(
                    l,
                    liveIncident.emergencyType,
                  ),
                ),
              ),
            ),
            icon: const Icon(Icons.map_outlined),
            tooltip: l.text('openFullMap'),
          ),
          IconButton(
            onPressed: () =>
                ref.invalidate(incidentDetailProvider(liveIncident.id)),
            icon: const Icon(Icons.refresh),
            tooltip: l.text('refresh'),
          ),
        ],
      ),
      body: QaPageFrame(
        child: ListView(
          children: [
            QaHeroCard(
              eyebrow: l.text('emergencyActive'),
              title: _headline(l, liveIncident.status),
              message: l.text('confirmed'),
              icon: Icons.verified_rounded,
              color: _headerColor(liveIncident.status),
            ),
            const SizedBox(height: 16),
            SmartAidMapView(
              centerLatitude: liveIncident.latitude,
              centerLongitude: liveIncident.longitude,
              height: 230,
              showFilters: true,
              markers: mapMarkers,
              polylines: polylines,
            ),
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => LiveMapPage(
                      initialFocusLat: liveIncident.latitude,
                      initialFocusLon: liveIncident.longitude,
                      initialFocusLabel: emergencyTypeLabel(
                        l,
                        liveIncident.emergencyType,
                      ),
                    ),
                  ),
                ),
                icon: const Icon(Icons.open_in_full_rounded, size: 16),
                label: Text(l.text('openFullMap')),
              ),
            ),
            const SizedBox(height: 16),
            QaCard(
              child: Column(
                children: [
                  _detailWidget(
                    context,
                    l.text('status'),
                    StatusPill(
                      label: incidentStatusLabel(l, liveIncident.status),
                      color: _headerColor(liveIncident.status),
                    ),
                  ),
                  const Divider(height: 22),
                  _detailWidget(
                    context,
                    l.text('priority'),
                    StatusPill(
                      label: priorityLabel(l, liveIncident.priority),
                      color: priorityColor(liveIncident.priority),
                    ),
                  ),
                  const Divider(height: 22),
                  _detail(
                    context,
                    l.text('exactLocation'),
                    '${liveIncident.latitude.toStringAsFixed(5)}, ${liveIncident.longitude.toStringAsFixed(5)}',
                  ),
                  const Divider(height: 22),
                  _detail(context, l.text('incidentId'), liveIncident.id),
                  if (liveIncident.notes != null &&
                      liveIncident.notes!.trim().isNotEmpty) ...[
                    const Divider(height: 22),
                    _detail(
                      context,
                      l.text('emergencyNotes'),
                      liveIncident.notes!,
                    ),
                  ],
                  if (liveIncident.assignedAmbulanceId != null) ...[
                    const Divider(height: 22),
                    _detail(
                      context,
                      l.text('assignedAmbulance'),
                      selectedAmbulance?.callSign ??
                          liveIncident.assignedAmbulanceId!,
                    ),
                  ],
                  if (liveIncident.etaToSceneMinutes != null) ...[
                    const Divider(height: 22),
                    _detail(
                      context,
                      l.text('etaToScene'),
                      '${liveIncident.etaToSceneMinutes} ${l.text('minutes')}',
                    ),
                  ],
                  if (liveIncident.assignedHospitalId != null) ...[
                    const Divider(height: 22),
                    _detail(
                      context,
                      l.text('selectedHospital'),
                      selectedHospital?.name ??
                          liveIncident.assignedHospitalId!,
                    ),
                  ],
                  if (liveIncident.etaToHospitalMinutes != null) ...[
                    const Divider(height: 22),
                    _detail(
                      context,
                      l.text('etaToHospital'),
                      '${liveIncident.etaToHospitalMinutes} ${l.text('minutes')}',
                    ),
                  ],
                  if (liveIncident.assignedDoctorId != null) ...[
                    const Divider(height: 22),
                    _detail(
                      context,
                      l.text('assignedDoctor'),
                      liveIncident.assignedDoctorId!,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 22),
            details.when(
              loading: () => const QaCard(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
              error: (_, _) => QaCard(
                child: Text(
                  l.text('networkError'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              data: (detail) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (detail.responders.isNotEmpty) ...[
                    SectionHeader(title: l.text('assignedResponders')),
                    const SizedBox(height: 10),
                    QaCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (
                            int i = 0;
                            i < detail.responders.length;
                            i++
                          ) ...[
                            if (i > 0) const Divider(height: 20),
                            _ResponderTile(responder: detail.responders[i]),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                  SectionHeader(title: l.text('timeline')),
                  const SizedBox(height: 10),
                  QaCard(child: _Timeline(events: detail.timeline)),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(
              l.text('disclaimer'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (canCancel) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _cancelling ? null : _cancel,
                icon: _cancelling
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.cancel_outlined),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.emergencyRed,
                ),
                label: Text(l.text('cancelEmergency')),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Color _headerColor(String status) => status == 'RESOLVED'
      ? AppTheme.success
      : status == 'CANCELLED'
      ? Colors.grey
      : AppTheme.emergencyRed;
  String _headline(AppLocalizations l, String status) => status == 'RESOLVED'
      ? l.text('statusCompleted')
      : status == 'CANCELLED'
      ? l.text('statusCancelled')
      : l.text('helpArranged');
  Widget _detail(BuildContext context, String label, String value) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppTheme.textMuted,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      const SizedBox(width: 12),
      Flexible(
        child: Text(
          value,
          textAlign: TextAlign.end,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    ],
  );

  Widget _detailWidget(BuildContext context, String label, Widget trailing) =>
      Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppTheme.textMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          trailing,
        ],
      );
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.events});
  final List<IncidentTimelineEvent> events;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (events.isEmpty) return Text(l.text('loading'));
    return Column(
      children: [
        for (var index = 0; index < events.length; index++)
          _event(context, l, events[index], index == events.length - 1),
      ],
    );
  }

  Widget _event(
    BuildContext context,
    AppLocalizations l,
    IncidentTimelineEvent event,
    bool last,
  ) {
    final time = MaterialLocalizations.of(
      context,
    ).formatTimeOfDay(TimeOfDay.fromDateTime(event.occurredAt.toLocal()));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            const Icon(Icons.check_circle, color: AppTheme.success, size: 20),
            if (!last)
              Container(
                height: 32,
                width: 2,
                color: AppTheme.success.withValues(alpha: .35),
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  incidentStatusLabel(l, event.status),
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                if (event.reason != null)
                  Text(
                    event.reason!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                Text(time, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ResponderTile extends StatelessWidget {
  const _ResponderTile({required this.responder});
  final EmergencyResponder responder;

  String _taskLabel(AppLocalizations l, String taskType) => switch (taskType) {
    'PRIMARY_RESPONSE' => l.text('taskPrimaryResponse'),
    'TRIAGE_CPR_SUPPORT' => l.text('taskTriageCprSupport'),
    'AED_CROWD_CONTROL' => l.text('taskAedCrowdControl'),
    _ => taskType,
  };

  Color _taskColor(String taskType) => switch (taskType) {
    'PRIMARY_RESPONSE' => AppTheme.emergencyRed,
    'TRIAGE_CPR_SUPPORT' => Colors.orange,
    'AED_CROWD_CONTROL' => Colors.blue,
    _ => Colors.teal,
  };

  IconData _taskIcon(String taskType) => switch (taskType) {
    'PRIMARY_RESPONSE' => Icons.health_and_safety,
    'TRIAGE_CPR_SUPPORT' => Icons.favorite,
    'AED_CROWD_CONTROL' => Icons.electric_bolt,
    _ => Icons.person_pin,
  };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final color = _taskColor(responder.taskType);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(_taskIcon(responder.taskType), color: color, size: 24),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                responder.volunteerName,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      _taskLabel(l, responder.taskType),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                  ),
                  Text(
                    responder.responseStatus,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              if (responder.taskNotes != null &&
                  responder.taskNotes!.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  responder.taskNotes!,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: AppTheme.textMuted),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.timer_outlined,
                  size: 14,
                  color: AppTheme.navy,
                ),
                const SizedBox(width: 3),
                Text(
                  '${responder.etaMinutes}m',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.navy,
                  ),
                ),
              ],
            ),
            Text(
              'ETA',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontSize: 10),
            ),
          ],
        ),
      ],
    );
  }
}
