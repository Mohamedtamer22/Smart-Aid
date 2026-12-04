import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_widgets.dart';
import '../../shared/widgets/language_toggle_button.dart';
import '../../shared/widgets/notification_bell_button.dart';
import '../analytics/analytics_page.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_repository.dart';
import '../disaster/disaster_management_page.dart';
import '../map/live_map_page.dart';
import '../resources/nearby_resources_page.dart';
import 'ems_controller.dart';
import 'ems_repository.dart';
import 'smart_er_page.dart';

class EmsDashboardPage extends ConsumerStatefulWidget {
  const EmsDashboardPage({super.key, required this.session});
  final Session session;

  @override
  ConsumerState<EmsDashboardPage> createState() => _EmsDashboardPageState();
}

class _EmsDashboardPageState extends ConsumerState<EmsDashboardPage> {
  String? _assigningIncident;
  Timer? _syncTimer;

  @override
  void initState() {
    super.initState();
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      _syncTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (mounted && _assigningIncident == null) {
          ref.invalidate(emsDashboardProvider);
        }
      });
    }
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(emsDashboardProvider);
    await ref.read(emsDashboardProvider.future);
  }

  Future<void> _assign(EmsIncident incident) async {
    if (_assigningIncident != null) return;
    setState(() => _assigningIncident = incident.id);
    try {
      await ref.read(emsRepositoryProvider).assign(incident.id);
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).text('emsAssigned')),
          ),
        );
      }
    } on ApiFailure {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).text('emsActionFailed')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _assigningIncident = null);
    }
  }

  Future<void> _openMultiResponderDispatch(EmsIncident incident) async {
    final dispatched = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _MultiResponderDispatchSheet(
        incident: incident,
        onDispatch: (assignments) async {
          await ref
              .read(emsRepositoryProvider)
              .assignResponders(incident.id, assignments);
          await _refresh();
        },
      ),
    );
    if (dispatched == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).text('respondersDispatched'),
          ),
        ),
      );
    }
  }

  Future<void> _assignAmbulanceDialog(EmsIncident incident) async {
    final l = AppLocalizations.of(context);
    try {
      final ambs = await ref.read(emsRepositoryProvider).listAmbulances();
      if (!mounted) return;
      if (ambs.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('noRecommendationsFound'))));
        return;
      }
      String selectedAmbId = ambs.first['id'].toString();
      final etaCtrl = TextEditingController(text: '8');
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: Text(l.text('assignAmbulance')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedAmbId,
                  items: ambs
                      .map(
                        (a) => DropdownMenuItem(
                          value: a['id'].toString(),
                          child: Text(
                            '${a['callSign']} (${a['status']})',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => selectedAmbId = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: etaCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: l.text('etaToScene')),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l.text('cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l.text('assignAmbulance')),
              ),
            ],
          ),
        ),
      );
      final eta = int.tryParse(etaCtrl.text.trim());
      etaCtrl.dispose();
      if (ok != true || !mounted) return;
      await ref
          .read(emsRepositoryProvider)
          .assignAmbulance(
            incident.id,
            ambulanceId: selectedAmbId,
            etaMinutes: eta,
          );
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('ambulanceAssignedMsg'))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('emsActionFailed'))));
      }
    }
  }

  Future<void> _assignDoctorDialog(EmsIncident incident) async {
    final l = AppLocalizations.of(context);
    try {
      final docs = await ref.read(emsRepositoryProvider).listDoctors();
      final ownedDocs = docs
          .where((d) => d['ownerUserId'] != null)
          .toList();
      if (!mounted) return;
      if (ownedDocs.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('noRecommendationsFound'))));
        return;
      }
      String selectedDoctorUserId = ownedDocs.first['ownerUserId'].toString();
      final notesCtrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: Text(l.text('assignDoctor')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedDoctorUserId,
                  items: ownedDocs
                      .map(
                        (d) => DropdownMenuItem(
                          value: d['ownerUserId'].toString(),
                          child: Text(
                            '${d['name']} (${d['specialty'] ?? 'MD'})',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => selectedDoctorUserId = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  decoration: InputDecoration(
                    labelText: l.text('optionalNotes'),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l.text('cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l.text('assignDoctor')),
              ),
            ],
          ),
        ),
      );
      final notes = notesCtrl.text.trim();
      notesCtrl.dispose();
      if (ok != true || !mounted) return;
      await ref
          .read(emsRepositoryProvider)
          .assignDoctor(
            incident.id,
            doctorUserId: selectedDoctorUserId,
            notes: notes,
          );
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('doctorAssignedMsg'))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('emsActionFailed'))));
      }
    }
  }

  Future<void> _updateStatusDialog(EmsIncident incident) async {
    final l = AppLocalizations.of(context);
    const statuses = [
      'EMS_ASSIGNED',
      'AMBULANCE_ASSIGNED',
      'IN_TRANSIT',
      'HOSPITAL_SELECTED',
      'AT_HOSPITAL',
      'RESOLVED',
    ];
    String selected = statuses.contains(incident.status)
        ? incident.status
        : statuses.first;
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(l.text('updateStatus')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selected,
                items: statuses
                    .map(
                      (s) => DropdownMenuItem(
                        value: s,
                        child: Text(_statusLabel(l, s)),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDlg(() => selected = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                decoration: InputDecoration(labelText: l.text('optionalNotes')),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l.text('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l.text('updateStatus')),
            ),
          ],
        ),
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await ref
          .read(emsRepositoryProvider)
          .updateIncidentStatus(
            incident.id,
            status: selected,
            reason: reason.isEmpty ? null : reason,
          );
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.text('incidentStatusUpdated'))),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('emsActionFailed'))));
      }
    }
  }

  Future<void> _createHandoverDialog(EmsIncident incident) async {
    final l = AppLocalizations.of(context);
    try {
      final hospitals = await ref.read(emsRepositoryProvider).listHospitals();
      if (!mounted) return;
      if (hospitals.isEmpty && incident.assignedHospitalId == null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('emsActionFailed'))));
        return;
      }
      String hospitalId =
          incident.assignedHospitalId ?? hospitals.first['id'].toString();
      final triageCtrl = TextEditingController();
      final vitalsCtrl = TextEditingController();
      final interventionsCtrl = TextEditingController();
      final allergyCtrl = TextEditingController();
      final medCtrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: Text(l.text('createHandover')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hospitals.isNotEmpty)
                    DropdownButtonFormField<String>(
                      initialValue: hospitals.any((h) => h['id'] == hospitalId)
                          ? hospitalId
                          : hospitals.first['id'].toString(),
                      items: hospitals
                          .map(
                            (h) => DropdownMenuItem(
                              value: h['id'].toString(),
                              child: Text(h['name']?.toString() ?? 'Hospital'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setDlg(() => hospitalId = v);
                      },
                    ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: triageCtrl,
                    decoration: InputDecoration(
                      labelText: l.text('triageSummary'),
                    ),
                  ),
                  TextField(
                    controller: vitalsCtrl,
                    decoration: InputDecoration(labelText: l.text('vitalSigns')),
                  ),
                  TextField(
                    controller: interventionsCtrl,
                    decoration: InputDecoration(
                      labelText: l.text('interventions'),
                    ),
                  ),
                  TextField(
                    controller: allergyCtrl,
                    decoration: InputDecoration(
                      labelText: l.text('allergyAlerts'),
                    ),
                  ),
                  TextField(
                    controller: medCtrl,
                    decoration: InputDecoration(
                      labelText: l.text('medicationNotes'),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l.text('cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l.text('createHandover')),
              ),
            ],
          ),
        ),
      );
      final triageSummary = triageCtrl.text;
      final vitals = vitalsCtrl.text;
      final interventions = interventionsCtrl.text;
      final allergy = allergyCtrl.text;
      final med = medCtrl.text;
      triageCtrl.dispose();
      vitalsCtrl.dispose();
      interventionsCtrl.dispose();
      allergyCtrl.dispose();
      medCtrl.dispose();
      if (ok != true || !mounted) return;
      await ref
          .read(emsRepositoryProvider)
          .createHandover(
            incidentId: incident.id,
            receivingHospitalId: hospitalId,
            triageSummary: triageSummary,
            vitalSigns: vitals,
            interventionsAdministered: interventions,
            allergyAlerts: allergy,
            medicationNotes: med,
          );
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('handoverSubmitted'))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('emsActionFailed'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final dashboard = ref.watch(emsDashboardProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.text('emsDashboard')),
        actions: [
          const LanguageToggleButton(isCompact: true),
          const NotificationBellButton(),
          IconButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const LiveMapPage()),
            ),
            icon: const Icon(Icons.map_outlined),
            tooltip: l.text('liveMap'),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const DisasterManagementPage(),
              ),
            ),
            icon: const Icon(Icons.emergency_outlined),
            tooltip: l.text('disasterManagement'),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AnalyticsPage()),
            ),
            icon: const Icon(Icons.analytics_outlined),
            tooltip: l.text('analytics'),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const NearbyResourcesPage(),
              ),
            ),
            icon: const Icon(Icons.local_hospital_outlined),
            tooltip: l.text('resources'),
          ),
          IconButton(
            onPressed: _assigningIncident == null ? _refresh : null,
            icon: const Icon(Icons.refresh),
            tooltip: l.text('refresh'),
          ),
          IconButton(
            onPressed: () =>
                ref.read(sessionControllerProvider.notifier).logout(),
            icon: const Icon(Icons.logout),
            tooltip: l.text('signOut'),
          ),
        ],
      ),
      body: dashboard.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_outlined,
                  size: 48,
                  color: AppTheme.emergencyRed,
                ),
                const SizedBox(height: 16),
                Text(
                  l.text('networkError'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh),
                  label: Text(l.text('retry')),
                ),
              ],
            ),
          ),
        ),
        data: (data) => QaPageFrame(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                QaPageHeader(
                  title: l.text('operationsCenter'),
                  subtitle: l.text('smartErDecisionSupport'),
                ),
                const SizedBox(height: 20),
                QaHeroCard(
                  eyebrow: l.text('emsDashboard'),
                  title:
                      '${data.activeIncidents} ${l.text('activeEmergencies')}',
                  message: data.criticalIncidents == 0
                      ? l.text('noActiveEmergencies')
                      : '${data.criticalIncidents} ${l.text('criticalIncidents')}',
                  icon: Icons.monitor_heart_outlined,
                  color: AppTheme.navy,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: QaMetricCard(
                        icon: Icons.emergency_outlined,
                        label: l.text('activeIncidents'),
                        value: data.activeIncidents.toString(),
                        color: AppTheme.blue,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: QaMetricCard(
                        icon: Icons.priority_high,
                        label: l.text('criticalIncidents'),
                        value: data.criticalIncidents.toString(),
                        color: AppTheme.emergencyRed,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const DisasterManagementPage(),
                          ),
                        ),
                        icon: const Icon(
                          Icons.emergency,
                          color: AppTheme.emergencyRed,
                          size: 18,
                        ),
                        label: Text(l.text('disasterManagement')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const LiveMapPage(),
                          ),
                        ),
                        icon: const Icon(
                          Icons.map_rounded,
                          color: AppTheme.blue,
                          size: 18,
                        ),
                        label: Text(l.text('liveMap')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AnalyticsPage(),
                    ),
                  ),
                  icon: const Icon(
                    Icons.analytics,
                    color: Colors.deepPurple,
                    size: 18,
                  ),
                  label: Text(l.text('analytics')),
                ),
                const SizedBox(height: 20),
                SectionHeader(title: l.text('activeEmergencies')),
                const SizedBox(height: 10),
                if (data.incidents.isEmpty)
                  QaCard(
                    child: EmptyState(
                      icon: Icons.check_circle_outline,
                      title: l.text('noActiveEmergencies'),
                      message: l.text('disclaimer'),
                    ),
                  )
                else
                  ...data.incidents.map(
                    (incident) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _IncidentCard(
                        incident: incident,
                        assigning: _assigningIncident == incident.id,
                        onAssign: () => _assign(incident),
                        onMultiDispatch: () =>
                            _openMultiResponderDispatch(incident),
                        onAssignAmbulance: () =>
                            _assignAmbulanceDialog(incident),
                        onAssignDoctor: () => _assignDoctorDialog(incident),
                        onUpdateStatus: () => _updateStatusDialog(incident),
                        onCreateHandover: () =>
                            _createHandoverDialog(incident),
                        onOpenSmartEr: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => SmartErPage(
                              incidentId: incident.id,
                              emergencyType: _emergencyLabel(
                                l,
                                incident.emergencyType,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  l.text('disclaimer'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _IncidentCard extends StatelessWidget {
  const _IncidentCard({
    required this.incident,
    required this.assigning,
    required this.onAssign,
    required this.onMultiDispatch,
    required this.onAssignAmbulance,
    required this.onAssignDoctor,
    required this.onUpdateStatus,
    required this.onCreateHandover,
    required this.onOpenSmartEr,
  });
  final EmsIncident incident;
  final bool assigning;
  final VoidCallback onAssign;
  final VoidCallback onMultiDispatch;
  final VoidCallback onAssignAmbulance;
  final VoidCallback onAssignDoctor;
  final VoidCallback onUpdateStatus;
  final VoidCallback onCreateHandover;
  final VoidCallback onOpenSmartEr;

  /*
   * Dialog actions are owned by [_EmsDashboardPageState], which supplies the
   * callbacks above. The duplicated implementations below were accidentally
   * copied into this stateless presentation widget; they cannot access
   * `context`, `ref`, or `mounted` and must not be compiled here.
   */
  /*
  Future<void> _assignAmbulanceDialog(EmsIncident incident) async {
    final l = AppLocalizations.of(context);
    try {
      final ambs = await ref.read(emsRepositoryProvider).listAmbulances();
      if (!mounted) return;
      if (ambs.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('noRecommendationsFound'))));
        return;
      }
      String selectedAmbId = ambs.first['id'].toString();
      final etaCtrl = TextEditingController(text: '8');
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: Text(l.text('assignAmbulance')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedAmbId,
                  items: ambs
                      .map(
                        (a) => DropdownMenuItem(
                          value: a['id'].toString(),
                          child: Text(
                            '${a['callSign']} (${a['status']})',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => selectedAmbId = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: etaCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: l.text('etaToScene')),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l.text('cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l.text('assignAmbulance')),
              ),
            ],
          ),
        ),
      );
      final eta = int.tryParse(etaCtrl.text.trim());
      etaCtrl.dispose();
      if (ok != true || !mounted) return;
      await ref
          .read(emsRepositoryProvider)
          .assignAmbulance(
            incident.id,
            ambulanceId: selectedAmbId,
            etaMinutes: eta,
          );
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('ambulanceAssignedMsg'))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('emsActionFailed'))));
      }
    }
  }

  Future<void> _assignDoctorDialog(EmsIncident incident) async {
    final l = AppLocalizations.of(context);
    try {
      final docs = await ref.read(emsRepositoryProvider).listDoctors();
      final ownedDocs = docs
          .where((d) => d['ownerUserId'] != null)
          .toList();
      if (!mounted) return;
      if (ownedDocs.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('noRecommendationsFound'))));
        return;
      }
      String selectedDoctorUserId = ownedDocs.first['ownerUserId'].toString();
      final notesCtrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: Text(l.text('assignDoctor')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedDoctorUserId,
                  items: ownedDocs
                      .map(
                        (d) => DropdownMenuItem(
                          value: d['ownerUserId'].toString(),
                          child: Text(
                            '${d['name']} (${d['specialty'] ?? 'MD'})',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => selectedDoctorUserId = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  decoration: InputDecoration(
                    labelText: l.text('optionalNotes'),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l.text('cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l.text('assignDoctor')),
              ),
            ],
          ),
        ),
      );
      final notes = notesCtrl.text.trim();
      notesCtrl.dispose();
      if (ok != true || !mounted) return;
      await ref
          .read(emsRepositoryProvider)
          .assignDoctor(
            incident.id,
            doctorUserId: selectedDoctorUserId,
            notes: notes,
          );
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('doctorAssignedMsg'))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('emsActionFailed'))));
      }
    }
  }

  Future<void> _updateStatusDialog(EmsIncident incident) async {
    final l = AppLocalizations.of(context);
    const statuses = [
      'EMS_ASSIGNED',
      'AMBULANCE_ASSIGNED',
      'IN_TRANSIT',
      'HOSPITAL_SELECTED',
      'AT_HOSPITAL',
      'RESOLVED',
    ];
    String selected = statuses.contains(incident.status)
        ? incident.status
        : statuses.first;
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(l.text('updateStatus')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selected,
                items: statuses
                    .map(
                      (s) => DropdownMenuItem(
                        value: s,
                        child: Text(_statusLabel(l, s)),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDlg(() => selected = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                decoration: InputDecoration(labelText: l.text('optionalNotes')),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l.text('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l.text('updateStatus')),
            ),
          ],
        ),
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await ref
          .read(emsRepositoryProvider)
          .updateIncidentStatus(
            incident.id,
            status: selected,
            reason: reason.isEmpty ? null : reason,
          );
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.text('incidentStatusUpdated'))),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('emsActionFailed'))));
      }
    }
  }

  Future<void> _createHandoverDialog(EmsIncident incident) async {
    final l = AppLocalizations.of(context);
    try {
      final hospitals = await ref.read(emsRepositoryProvider).listHospitals();
      if (!mounted) return;
      if (hospitals.isEmpty && incident.assignedHospitalId == null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('emsActionFailed'))));
        return;
      }
      String hospitalId =
          incident.assignedHospitalId ?? hospitals.first['id'].toString();
      final triageCtrl = TextEditingController();
      final vitalsCtrl = TextEditingController();
      final interventionsCtrl = TextEditingController();
      final allergyCtrl = TextEditingController();
      final medCtrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: Text(l.text('createHandover')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hospitals.isNotEmpty)
                    DropdownButtonFormField<String>(
                      initialValue: hospitals.any((h) => h['id'] == hospitalId)
                          ? hospitalId
                          : hospitals.first['id'].toString(),
                      items: hospitals
                          .map(
                            (h) => DropdownMenuItem(
                              value: h['id'].toString(),
                              child: Text(h['name']?.toString() ?? 'Hospital'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setDlg(() => hospitalId = v);
                      },
                    ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: triageCtrl,
                    decoration: InputDecoration(
                      labelText: l.text('triageSummary'),
                    ),
                  ),
                  TextField(
                    controller: vitalsCtrl,
                    decoration: InputDecoration(labelText: l.text('vitalSigns')),
                  ),
                  TextField(
                    controller: interventionsCtrl,
                    decoration: InputDecoration(
                      labelText: l.text('interventions'),
                    ),
                  ),
                  TextField(
                    controller: allergyCtrl,
                    decoration: InputDecoration(
                      labelText: l.text('allergyAlerts'),
                    ),
                  ),
                  TextField(
                    controller: medCtrl,
                    decoration: InputDecoration(
                      labelText: l.text('medicationNotes'),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l.text('cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l.text('createHandover')),
              ),
            ],
          ),
        ),
      );
      final triageSummary = triageCtrl.text;
      final vitals = vitalsCtrl.text;
      final interventions = interventionsCtrl.text;
      final allergy = allergyCtrl.text;
      final med = medCtrl.text;
      triageCtrl.dispose();
      vitalsCtrl.dispose();
      interventionsCtrl.dispose();
      allergyCtrl.dispose();
      medCtrl.dispose();
      if (ok != true || !mounted) return;
      await ref
          .read(emsRepositoryProvider)
          .createHandover(
            incidentId: incident.id,
            receivingHospitalId: hospitalId,
            triageSummary: triageSummary,
            vitalSigns: vitals,
            interventionsAdministered: interventions,
            allergyAlerts: allergy,
            medicationNotes: med,
          );
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('handoverSubmitted'))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('emsActionFailed'))));
      }
    }
  }

  */
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final actionable =
        incident.status == 'SEARCHING' ||
        incident.status == 'RESPONDER_ASSIGNED';
    const eligibleMultiStatuses = {
      'SEARCHING',
      'RESPONDER_ASSIGNED',
      'EMS_ASSIGNED',
      'AMBULANCE_ASSIGNED',
      'IN_TRANSIT',
      'HOSPITAL_SELECTED',
    };
    final canMultiDispatch = eligibleMultiStatuses.contains(incident.status);
    final priorityColor = incident.priority == 'CRITICAL'
        ? AppTheme.emergencyRed
        : AppTheme.warning;
    return QaCard(
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 5, color: priorityColor),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: priorityColor.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.emergency_outlined,
                            color: priorityColor,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _emergencyLabel(l, incident.emergencyType),
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _statusLabel(l, incident.status),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              if (incident.etaToSceneMinutes != null ||
                                  incident.etaToHospitalMinutes != null ||
                                  incident.assignedAmbulanceId != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      if (incident.etaToSceneMinutes != null)
                                        StatusPill(
                                          label:
                                              '${l.text('etaToScene')}: ${incident.etaToSceneMinutes}m',
                                          color: const Color(0xFF7C3AED),
                                        ),
                                      if (incident.etaToHospitalMinutes != null)
                                        StatusPill(
                                          label:
                                              '${l.text('etaToHospital')}: ${incident.etaToHospitalMinutes}m',
                                          color: AppTheme.success,
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusPill(
                          label: _priorityLabel(l, incident.priority),
                          color: priorityColor,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (actionable) ...[
                      FilledButton.icon(
                        onPressed: assigning ? null : onAssign,
                        icon: assigning
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.support_agent_rounded),
                        label: Text(l.text('startEmsCoordination')),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (canMultiDispatch) ...[
                      OutlinedButton.icon(
                        onPressed: onMultiDispatch,
                        icon: const Icon(
                          Icons.groups_rounded,
                          color: AppTheme.blue,
                        ),
                        label: Text(l.text('multiResponderDispatch')),
                      ),
                      const SizedBox(height: 8),
                    ],
                    OutlinedButton.icon(
                      onPressed: onOpenSmartEr,
                      icon: const Icon(
                        Icons.local_hospital_rounded,
                        color: AppTheme.mintTeal,
                      ),
                      label: Text(l.text('openSmartEr')),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: onAssignAmbulance,
                          icon: const Icon(
                            Icons.airport_shuttle_rounded,
                            size: 16,
                            color: Color(0xFF7C3AED),
                          ),
                          label: Text(l.text('assignAmbulance')),
                        ),
                        OutlinedButton.icon(
                          onPressed: onAssignDoctor,
                          icon: const Icon(
                            Icons.medical_services_rounded,
                            size: 16,
                            color: Color(0xFF0F766E),
                          ),
                          label: Text(l.text('assignDoctor')),
                        ),
                        OutlinedButton.icon(
                          onPressed: onUpdateStatus,
                          icon: const Icon(Icons.sync_alt_rounded, size: 16),
                          label: Text(l.text('updateStatus')),
                        ),
                        OutlinedButton.icon(
                          onPressed: onCreateHandover,
                          icon: const Icon(
                            Icons.assignment_turned_in_outlined,
                            size: 16,
                          ),
                          label: Text(l.text('createHandover')),
                        ),
                      ],
                    ),
                    if (incident.hasCoordinates) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => LiveMapPage(
                              initialFocusLat: incident.latitude,
                              initialFocusLon: incident.longitude,
                              initialFocusLabel: _emergencyLabel(
                                l,
                                incident.emergencyType,
                              ),
                            ),
                          ),
                        ),
                        icon: const Icon(
                          Icons.location_on_outlined,
                          color: AppTheme.navy,
                        ),
                        label: Text(l.text('viewOnMap')),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _emergencyLabel(AppLocalizations l, String type) => switch (type) {
  'CARDIAC' => l.text('emergencyCardiac'),
  'TRAUMA' => l.text('emergencyTrauma'),
  'ACCIDENT' => l.text('emergencyAccident'),
  'MEDICAL' => l.text('emergencyMedical'),
  _ => l.text('emergencyOther'),
};
String _statusLabel(AppLocalizations l, String status) => switch (status) {
  'SEARCHING' => l.text('statusSearching'),
  'RESPONDER_ASSIGNED' => l.text('statusResponderAssigned'),
  'EMS_ASSIGNED' => l.text('statusEmsAssigned'),
  'AMBULANCE_ASSIGNED' => l.text('statusAmbulanceAssigned'),
  'IN_TRANSIT' => l.text('statusInTransit'),
  'HOSPITAL_SELECTED' => l.text('statusHospitalSelected'),
  'AT_HOSPITAL' => l.text('statusAtHospital'),
  _ => l.text('unknown'),
};
String _priorityLabel(AppLocalizations l, String priority) =>
    switch (priority) {
      'CRITICAL' => l.text('priorityCritical'),
      'HIGH' => l.text('priorityHigh'),
      'STANDARD' => l.text('priorityStandard'),
      'LOW' => l.text('priorityLow'),
      _ => l.text('unknown'),
    };

class _MultiResponderDispatchSheet extends ConsumerStatefulWidget {
  const _MultiResponderDispatchSheet({
    required this.incident,
    required this.onDispatch,
  });

  final EmsIncident incident;
  final Future<void> Function(List<Map<String, String>> assignments) onDispatch;

  @override
  ConsumerState<_MultiResponderDispatchSheet> createState() =>
      _MultiResponderDispatchSheetState();
}

class _ResponderSlot {
  _ResponderSlot({
    required this.id,
    required this.name,
    required this.skills,
    required this.taskType,
    required this.etaMinutes,
    required this.score,
    this.selected = true,
  });

  final String id;
  final String name;
  final String skills;
  String taskType;
  final int etaMinutes;
  final double score;
  bool selected;
}

class _MultiResponderDispatchSheetState
    extends ConsumerState<_MultiResponderDispatchSheet> {
  static const List<String> _defaultTaskOrder = [
    'PRIMARY_RESPONSE',
    'TRIAGE_CPR_SUPPORT',
    'AED_CROWD_CONTROL',
  ];

  bool _submitting = false;
  String? _submitError;
  final TextEditingController _notesController = TextEditingController();
  final Map<String, bool> _selectedById = {};
  final Map<String, String> _taskById = {};

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  List<_ResponderSlot> _buildSlots(
    List<SmartDispatchRecommendation> recommendations,
  ) {
    final slots = <_ResponderSlot>[];
    for (var i = 0; i < recommendations.length && i < 3; i++) {
      final rec = recommendations[i];
      final defaultTask = _defaultTaskOrder[i % _defaultTaskOrder.length];
      _selectedById.putIfAbsent(rec.responderId, () => true);
      _taskById.putIfAbsent(rec.responderId, () => defaultTask);
      slots.add(
        _ResponderSlot(
          id: rec.responderId,
          name: rec.displayName,
          skills: rec.matchingSkills.isNotEmpty
              ? rec.matchingSkills.join(' / ')
              : rec.reasons.join(' • '),
          taskType: _taskById[rec.responderId]!,
          etaMinutes: rec.etaMinutes,
          score: rec.score,
          selected: _selectedById[rec.responderId]!,
        ),
      );
    }
    return slots;
  }

  Future<void> _submit(List<_ResponderSlot> slots) async {
    final selectedSlots = slots.where((s) => s.selected).toList();
    if (selectedSlots.isEmpty) return;
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    try {
      final notes = _notesController.text.trim();
      final assignments = selectedSlots
          .map(
            (s) => <String, String>{
              'volunteerId': s.id,
              'taskType': s.taskType,
              if (notes.isNotEmpty) 'taskNotes': notes,
            },
          )
          .toList();
      await widget.onDispatch(assignments);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on ApiFailure catch (failure) {
      if (mounted) {
        final msg = failure.message ?? '';
        setState(() {
          _submitError = msg.isNotEmpty
              ? msg
              : AppLocalizations.of(context).text('emsActionFailed');
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitError = AppLocalizations.of(context).text('emsActionFailed');
        });
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _taskName(AppLocalizations l, String taskType) => switch (taskType) {
    'PRIMARY_RESPONSE' => l.text('taskPrimaryResponse'),
    'TRIAGE_CPR_SUPPORT' => l.text('taskTriageCprSupport'),
    'AED_CROWD_CONTROL' => l.text('taskAedCrowdControl'),
    _ => taskType,
  };

  /*
   * This sheet submits responder assignments through [widget.onDispatch]. The
   * following copied page-level dialogs are unrelated to that responsibility
   * and have no valid refresh owner in this state class.
   */
  /*
  Future<void> _assignAmbulanceDialog(EmsIncident incident) async {
    final l = AppLocalizations.of(context);
    try {
      final ambs = await ref.read(emsRepositoryProvider).listAmbulances();
      if (!mounted) return;
      if (ambs.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('noRecommendationsFound'))));
        return;
      }
      String selectedAmbId = ambs.first['id'].toString();
      final etaCtrl = TextEditingController(text: '8');
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: Text(l.text('assignAmbulance')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedAmbId,
                  items: ambs
                      .map(
                        (a) => DropdownMenuItem(
                          value: a['id'].toString(),
                          child: Text(
                            '${a['callSign']} (${a['status']})',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => selectedAmbId = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: etaCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: l.text('etaToScene')),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l.text('cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l.text('assignAmbulance')),
              ),
            ],
          ),
        ),
      );
      final eta = int.tryParse(etaCtrl.text.trim());
      etaCtrl.dispose();
      if (ok != true || !mounted) return;
      await ref
          .read(emsRepositoryProvider)
          .assignAmbulance(
            incident.id,
            ambulanceId: selectedAmbId,
            etaMinutes: eta,
          );
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('ambulanceAssignedMsg'))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('emsActionFailed'))));
      }
    }
  }

  Future<void> _assignDoctorDialog(EmsIncident incident) async {
    final l = AppLocalizations.of(context);
    try {
      final docs = await ref.read(emsRepositoryProvider).listDoctors();
      final ownedDocs = docs
          .where((d) => d['ownerUserId'] != null)
          .toList();
      if (!mounted) return;
      if (ownedDocs.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('noRecommendationsFound'))));
        return;
      }
      String selectedDoctorUserId = ownedDocs.first['ownerUserId'].toString();
      final notesCtrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: Text(l.text('assignDoctor')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedDoctorUserId,
                  items: ownedDocs
                      .map(
                        (d) => DropdownMenuItem(
                          value: d['ownerUserId'].toString(),
                          child: Text(
                            '${d['name']} (${d['specialty'] ?? 'MD'})',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => selectedDoctorUserId = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  decoration: InputDecoration(
                    labelText: l.text('optionalNotes'),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l.text('cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l.text('assignDoctor')),
              ),
            ],
          ),
        ),
      );
      final notes = notesCtrl.text.trim();
      notesCtrl.dispose();
      if (ok != true || !mounted) return;
      await ref
          .read(emsRepositoryProvider)
          .assignDoctor(
            incident.id,
            doctorUserId: selectedDoctorUserId,
            notes: notes,
          );
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('doctorAssignedMsg'))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('emsActionFailed'))));
      }
    }
  }

  Future<void> _updateStatusDialog(EmsIncident incident) async {
    final l = AppLocalizations.of(context);
    const statuses = [
      'EMS_ASSIGNED',
      'AMBULANCE_ASSIGNED',
      'IN_TRANSIT',
      'HOSPITAL_SELECTED',
      'AT_HOSPITAL',
      'RESOLVED',
    ];
    String selected = statuses.contains(incident.status)
        ? incident.status
        : statuses.first;
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(l.text('updateStatus')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selected,
                items: statuses
                    .map(
                      (s) => DropdownMenuItem(
                        value: s,
                        child: Text(_statusLabel(l, s)),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDlg(() => selected = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                decoration: InputDecoration(labelText: l.text('optionalNotes')),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l.text('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l.text('updateStatus')),
            ),
          ],
        ),
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await ref
          .read(emsRepositoryProvider)
          .updateIncidentStatus(
            incident.id,
            status: selected,
            reason: reason.isEmpty ? null : reason,
          );
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.text('incidentStatusUpdated'))),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('emsActionFailed'))));
      }
    }
  }

  Future<void> _createHandoverDialog(EmsIncident incident) async {
    final l = AppLocalizations.of(context);
    try {
      final hospitals = await ref.read(emsRepositoryProvider).listHospitals();
      if (!mounted) return;
      if (hospitals.isEmpty && incident.assignedHospitalId == null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('emsActionFailed'))));
        return;
      }
      String hospitalId =
          incident.assignedHospitalId ?? hospitals.first['id'].toString();
      final triageCtrl = TextEditingController();
      final vitalsCtrl = TextEditingController();
      final interventionsCtrl = TextEditingController();
      final allergyCtrl = TextEditingController();
      final medCtrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: Text(l.text('createHandover')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hospitals.isNotEmpty)
                    DropdownButtonFormField<String>(
                      initialValue: hospitals.any((h) => h['id'] == hospitalId)
                          ? hospitalId
                          : hospitals.first['id'].toString(),
                      items: hospitals
                          .map(
                            (h) => DropdownMenuItem(
                              value: h['id'].toString(),
                              child: Text(h['name']?.toString() ?? 'Hospital'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setDlg(() => hospitalId = v);
                      },
                    ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: triageCtrl,
                    decoration: InputDecoration(
                      labelText: l.text('triageSummary'),
                    ),
                  ),
                  TextField(
                    controller: vitalsCtrl,
                    decoration: InputDecoration(labelText: l.text('vitalSigns')),
                  ),
                  TextField(
                    controller: interventionsCtrl,
                    decoration: InputDecoration(
                      labelText: l.text('interventions'),
                    ),
                  ),
                  TextField(
                    controller: allergyCtrl,
                    decoration: InputDecoration(
                      labelText: l.text('allergyAlerts'),
                    ),
                  ),
                  TextField(
                    controller: medCtrl,
                    decoration: InputDecoration(
                      labelText: l.text('medicationNotes'),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l.text('cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l.text('createHandover')),
              ),
            ],
          ),
        ),
      );
      final triageSummary = triageCtrl.text;
      final vitals = vitalsCtrl.text;
      final interventions = interventionsCtrl.text;
      final allergy = allergyCtrl.text;
      final med = medCtrl.text;
      triageCtrl.dispose();
      vitalsCtrl.dispose();
      interventionsCtrl.dispose();
      allergyCtrl.dispose();
      medCtrl.dispose();
      if (ok != true || !mounted) return;
      await ref
          .read(emsRepositoryProvider)
          .createHandover(
            incidentId: incident.id,
            receivingHospitalId: hospitalId,
            triageSummary: triageSummary,
            vitalSigns: vitals,
            interventionsAdministered: interventions,
            allergyAlerts: allergy,
            medicationNotes: med,
          );
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('handoverSubmitted'))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('emsActionFailed'))));
      }
    }
  }

  */
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final maxHeight = MediaQuery.of(context).size.height * 0.86;
    final recsAsync = ref.watch(
      smartDispatchRecommendationsProvider(widget.incident.id),
    );
    final slots = recsAsync.hasValue
        ? _buildSlots(recsAsync.value!)
        : const <_ResponderSlot>[];
    final hasSelection = slots.any((s) => s.selected);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.only(
          top: 16,
          left: 20,
          right: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 48,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.blue.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.group_add,
                    color: AppTheme.blue,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.text('multiResponderDispatch'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${widget.incident.id} • ${_emergencyLabel(l, widget.incident.emergencyType)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_submitError != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.softRed,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTheme.emergencyRed.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  _submitError!,
                  style: const TextStyle(
                    color: AppTheme.emergencyRed,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            Flexible(
              child: recsAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (_, _) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l.text('networkError'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () => ref.invalidate(
                          smartDispatchRecommendationsProvider(
                            widget.incident.id,
                          ),
                        ),
                        icon: const Icon(Icons.refresh),
                        label: Text(l.text('retry')),
                      ),
                    ],
                  ),
                ),
                data: (_) {
                  if (slots.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        l.text('noRecommendationsFound'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppTheme.textMuted,
                        ),
                      ),
                    );
                  }
                  return SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          l.text('assignedResponders'),
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ...slots.map(
                          (slot) => Card(
                            elevation: 0,
                            color: slot.selected
                                ? AppTheme.blue.withValues(alpha: 0.05)
                                : Colors.grey.shade50,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: slot.selected
                                    ? AppTheme.blue.withValues(alpha: 0.4)
                                    : Colors.grey.shade200,
                              ),
                            ),
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              child: Row(
                                children: [
                                  Checkbox(
                                    value: slot.selected,
                                    onChanged: (val) {
                                      setState(() {
                                        _selectedById[slot.id] = val ?? false;
                                      });
                                    },
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          slot.name,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                        Text(
                                          '${slot.skills.isNotEmpty ? '${slot.skills} • ' : ''}ETA ${slot.etaMinutes}m • ${l.text('smartScore')} ${slot.score.toStringAsFixed(0)}',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                        const SizedBox(height: 6),
                                        DropdownButton<String>(
                                          value: slot.taskType,
                                          isDense: true,
                                          isExpanded: true,
                                          underline: const SizedBox.shrink(),
                                          items: [
                                            DropdownMenuItem(
                                              value: 'PRIMARY_RESPONSE',
                                              child: Text(
                                                _taskName(
                                                  l,
                                                  'PRIMARY_RESPONSE',
                                                ),
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ),
                                            DropdownMenuItem(
                                              value: 'TRIAGE_CPR_SUPPORT',
                                              child: Text(
                                                _taskName(
                                                  l,
                                                  'TRIAGE_CPR_SUPPORT',
                                                ),
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ),
                                            DropdownMenuItem(
                                              value: 'AED_CROWD_CONTROL',
                                              child: Text(
                                                _taskName(
                                                  l,
                                                  'AED_CROWD_CONTROL',
                                                ),
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ),
                                          ],
                                          onChanged: slot.selected
                                              ? (newVal) {
                                                  if (newVal != null) {
                                                    setState(() {
                                                      _taskById[slot.id] =
                                                          newVal;
                                                    });
                                                  }
                                                }
                                              : null,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _notesController,
                          maxLines: 2,
                          decoration: InputDecoration(
                            labelText: l.text('taskNotesOptional'),
                            isDense: true,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _submitting || !hasSelection
                  ? null
                  : () => _submit(slots),
              icon: _submitting
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
              label: Text(l.text('assignResponders')),
            ),
          ],
        ),
      ),
    );
  }
}
