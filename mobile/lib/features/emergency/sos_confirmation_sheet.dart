import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/location/location_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_widgets.dart';
import '../offline/offline_emergency_page.dart';
import 'active_emergency_page.dart';
import 'emergency_presenter.dart';
import 'emergency_repository.dart';
import 'sos_controller.dart';

class SosConfirmationSheet extends ConsumerStatefulWidget {
  const SosConfirmationSheet({super.key, this.triage});
  final EmergencyTriage? triage;

  @override
  ConsumerState<SosConfirmationSheet> createState() =>
      _SosConfirmationSheetState();
}

class _SosConfirmationSheetState extends ConsumerState<SosConfirmationSheet> {
  static const _types = ['MEDICAL', 'CARDIAC', 'TRAUMA', 'ACCIDENT', 'OTHER'];

  late String _emergencyType;
  late final TextEditingController _notesController;

  @override
  void initState() {
    super.initState();
    _emergencyType = widget.triage?.selectedEmergencyType ?? 'MEDICAL';
    _notesController = TextEditingController(text: widget.triage?.notes ?? '');
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = ref.watch(sosControllerProvider);
    ref.listen<AsyncValue<EmergencyIncident?>>(
      sosControllerProvider,
      (previous, next) => next.when(
        data: (incident) {
          if (incident != null && Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ActiveEmergencyPage(incident: incident),
              ),
            );
            ref.read(sosControllerProvider.notifier).reset();
          }
        },
        error: (_, _) {},
        loading: () {},
      ),
    );
    final error = state.error;
    final SosFailureKind? failureKind = error is SosFailure ? error.kind : null;
    final errorText = failureKind == SosFailureKind.permission
        ? l.text('permissionDenied')
        : failureKind == SosFailureKind.location
        ? l.text('locationUnavailable')
        : error != null
        ? l.text('networkError')
        : null;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4.5,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Center(
              child: Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppTheme.heroGradient(AppTheme.emergencyRed),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.emergencyRed.withValues(alpha: 0.32),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.emergency_rounded,
                  color: Colors.white,
                  size: 34,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              l.text('sendEmergencyTitle'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            Text(
              l.text('sendEmergencyBody'),
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppTheme.textMuted),
            ),
            const SizedBox(height: 14),
            Text(
              l.text('selectEmergencyType'),
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: _types
                  .map(
                    (type) => ChoiceChip(
                      label: Text(emergencyTypeLabel(l, type)),
                      selected: _emergencyType == type,
                      onSelected: state.isLoading
                          ? null
                          : (_) => setState(() => _emergencyType = type),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notesController,
              maxLines: 2,
              maxLength: 500,
              enabled: !state.isLoading,
              decoration: InputDecoration(
                labelText: l.text('optionalNotes'),
                hintText: l.text('optionalNotesHint'),
              ),
            ),
            const SizedBox(height: 12),
            Consumer(
              builder: (context, ref, _) {
                final locAsync = ref.watch(userLocationProvider);
                return locAsync.when(
                  data: (result) {
                    if (result.hasPosition) {
                      final pos = result.position!;
                      final isApprox = result.isApproximate;
                      final accent = isApprox
                          ? AppTheme.warning
                          : AppTheme.success;
                      final bg = isApprox
                          ? AppTheme.softWarning
                          : AppTheme.softSuccess;
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.32),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isApprox
                                  ? Icons.location_searching_rounded
                                  : Icons.gps_fixed_rounded,
                              color: accent,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${isApprox ? l.text('lastKnownLocation') : l.text('gpsLocked')}: ${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    final statusText = switch (result.status) {
                      LocationStatus.serviceDisabled => l.text('gpsDisabled'),
                      LocationStatus.permissionDenied => l.text(
                        'permissionDenied',
                      ),
                      LocationStatus.permissionDeniedForever => l.text(
                        'permissionDeniedForever',
                      ),
                      _ => l.text('locationUnavailable'),
                    };
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.softWarning,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppTheme.warning.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.location_off_rounded,
                              color: AppTheme.warning,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  statusText,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.warning,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                TextButton(
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: () {
                                    final locSvc = ref.read(
                                      locationServiceProvider,
                                    );
                                    if (result.status ==
                                        LocationStatus.serviceDisabled) {
                                      locSvc.openLocationSettings();
                                    } else if (result.status ==
                                        LocationStatus
                                            .permissionDeniedForever) {
                                      locSvc.openAppSettings();
                                    } else {
                                      ref
                                          .read(userLocationProvider.notifier)
                                          .refreshLocation();
                                    }
                                  },
                                  child: Text(
                                    result.status ==
                                                LocationStatus
                                                    .serviceDisabled ||
                                            result.status ==
                                                LocationStatus
                                                    .permissionDeniedForever
                                        ? l.text('openSettings')
                                        : l.text('retry'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                );
              },
            ),
            if (state.isLoading)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: QaCard(
                  color: AppTheme.sky,
                  child: Row(
                    children: [
                      const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(l.text('gettingLocation'))),
                    ],
                  ),
                ),
              ),
            if (errorText != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: QaCard(
                  color: AppTheme.softRed,
                  borderColor: AppTheme.emergencyRed.withValues(alpha: 0.35),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: AppTheme.emergencyRed,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              errorText,
                              style: const TextStyle(
                                color: AppTheme.emergencyRed,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (failureKind == SosFailureKind.permission ||
                          failureKind == SosFailureKind.location) ...[
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () {
                            final svc = ref.read(locationServiceProvider);
                            if (failureKind == SosFailureKind.permission) {
                              svc.openAppSettings();
                            } else {
                              svc.openLocationSettings();
                            }
                          },
                          icon: const Icon(Icons.settings_outlined, size: 18),
                          label: Text(l.text('openSettings')),
                        ),
                      ],
                      if (failureKind == SosFailureKind.network) ...[
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const OfflineEmergencyPage(),
                              ),
                            );
                          },
                          icon: const Icon(Icons.wifi_off_rounded, size: 18),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFC2410C),
                            side: const BorderSide(color: Color(0xFFFDBA74)),
                          ),
                          label: Text(l.text('queueOfflineDraft')),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: state.isLoading
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: Text(l.text('cancel')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: state.isLoading
                        ? null
                        : () => ref
                              .read(sosControllerProvider.notifier)
                              .send(
                                triage: widget.triage,
                                emergencyType: _emergencyType,
                                notes: _notesController.text.trim().isEmpty
                                    ? null
                                    : _notesController.text.trim(),
                              ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.emergencyRed,
                    ),
                    child: Text(l.text('confirmSend')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
