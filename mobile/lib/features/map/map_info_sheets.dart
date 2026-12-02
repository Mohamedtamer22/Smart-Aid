import 'package:flutter/material.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_widgets.dart';
import '../emergency/emergency_presenter.dart';
import '../ems/smart_er_page.dart';
import '../resources/resource_repository.dart';
import 'map_models.dart';

void showIncidentInfoSheet(
  BuildContext context,
  MapIncidentMarker incident, {
  bool canOpenSmartEr = false,
}) {
  final l = AppLocalizations.of(context);
  final pColor = priorityColor(incident.priority);
  showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: pColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.emergency_rounded, color: pColor, size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        emergencyTypeLabel(l, incident.emergencyType),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        incidentStatusLabel(l, incident.status),
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusPill(
                  label: priorityLabel(l, incident.priority),
                  color: pColor,
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (incident.triagePriority != null)
              _InfoRow(
                label: l.text('triage'),
                value: incident.triagePriority!,
              ),
            _InfoRow(
              label: l.text('assignedResponders'),
              value: '${incident.assignedResponderCount}',
            ),
            if (incident.notesSummary != null &&
                incident.notesSummary!.trim().isNotEmpty)
              _InfoRow(
                label: l.text('emergencyNotes'),
                value: incident.notesSummary!,
              ),
            _InfoRow(
              label: l.text('exactLocation'),
              value:
                  '${incident.latitude.toStringAsFixed(4)}, ${incident.longitude.toStringAsFixed(4)}',
            ),
            const SizedBox(height: 14),
            Text(
              l.text('prototypeMapDisclaimer'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            if (canOpenSmartEr) ...[
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SmartErPage(
                        incidentId: incident.id,
                        emergencyType: emergencyTypeLabel(
                          l,
                          incident.emergencyType,
                        ),
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.local_hospital_rounded),
                label: Text(l.text('openSmartEr')),
                style: FilledButton.styleFrom(backgroundColor: AppTheme.navy),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l.isArabic ? 'إغلاق' : 'Close'),
            ),
          ],
        ),
      ),
    ),
  );
}

void showResponderInfoSheet(
  BuildContext context,
  MapResponderMarker responder,
) {
  final l = AppLocalizations.of(context);
  final statusColor = responder.available ? AppTheme.success : AppTheme.blue;
  showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.directions_car_rounded,
                    color: statusColor,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        responder.displayName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (responder.taskType != null)
                        Text(
                          responder.taskType!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                StatusPill(
                  label: responder.available
                      ? l.text('available')
                      : l.text('activeMission'),
                  color: statusColor,
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (responder.distanceKm != null)
              _InfoRow(
                label: l.text('distance'),
                value:
                    '${responder.distanceKm!.toStringAsFixed(1)} ${l.text('kilometers')}',
              ),
            _InfoRow(
              label: l.text('location'),
              value:
                  '${responder.latitude.toStringAsFixed(4)}, ${responder.longitude.toStringAsFixed(4)}',
            ),
            if (responder.skills.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: responder.skills
                    .map(
                      (s) => Chip(
                        label: Text(s, style: const TextStyle(fontSize: 11)),
                        visualDensity: VisualDensity.compact,
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              style: FilledButton.styleFrom(backgroundColor: AppTheme.navy),
              child: Text(l.isArabic ? 'إغلاق' : 'Close'),
            ),
          ],
        ),
      ),
    ),
  );
}

void showHospitalInfoSheet(BuildContext context, HospitalResource hospital) {
  final l = AppLocalizations.of(context);
  final cong = hospital.estimatedCongestion;
  final congColor = cong == null
      ? AppTheme.textMuted
      : cong >= 75
      ? AppTheme.emergencyRed
      : cong >= 45
      ? AppTheme.warning
      : AppTheme.success;

  showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.success.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.local_hospital_rounded,
                    color: AppTheme.success,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hospital.name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          StatusPill(
                            label: hospital.verified
                                ? l.text('verified')
                                : l.text('pendingVerification'),
                            color: hospital.verified
                                ? AppTheme.success
                                : AppTheme.warning,
                          ),
                          if (hospital.sandboxData)
                            StatusPill(
                              label: 'DEMO • LOCAL_SANDBOX',
                              color: AppTheme.blue,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (cong != null) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    l.text('congestionLevel'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '$cong%',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: congColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: (cong.clamp(0, 100)) / 100.0,
                color: congColor,
                backgroundColor: congColor.withValues(alpha: 0.15),
                minHeight: 7,
                borderRadius: BorderRadius.circular(99),
              ),
              const SizedBox(height: 12),
            ],
            if (hospital.specialties.isNotEmpty) ...[
              Text(
                l.text('specialtyMatch'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textMuted,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: hospital.specialties
                    .map(
                      (s) => Chip(
                        label: Text(s, style: const TextStyle(fontSize: 11)),
                        visualDensity: VisualDensity.compact,
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 10),
            ],
            if (hospital.resources.isNotEmpty) ...[
              Text(
                l.text('requiredResources'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textMuted,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: hospital.resources
                    .map(
                      (r) => Chip(
                        label: Text(r, style: const TextStyle(fontSize: 11)),
                        visualDensity: VisualDensity.compact,
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 10),
            ],
            _InfoRow(
              label: l.text('location'),
              value:
                  '${hospital.latitude.toStringAsFixed(4)}, ${hospital.longitude.toStringAsFixed(4)}',
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              style: FilledButton.styleFrom(backgroundColor: AppTheme.navy),
              child: Text(l.isArabic ? 'إغلاق' : 'Close'),
            ),
          ],
        ),
      ),
    ),
  );
}

void showAedInfoSheet(BuildContext context, AedResource aed) {
  final l = AppLocalizations.of(context);
  final available = aed.availabilityStatus == 'AVAILABLE';
  showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD97706).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.bolt_rounded,
                    color: Color(0xFFD97706),
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    aed.label,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                StatusPill(
                  label: aed.availabilityStatus,
                  color: available ? AppTheme.success : AppTheme.warning,
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (aed.distanceMeters != null)
              _InfoRow(
                label: l.text('distance'),
                value: '${aed.distanceMeters!.toStringAsFixed(0)} m',
              ),
            _InfoRow(
              label: l.text('location'),
              value:
                  '${aed.latitude.toStringAsFixed(4)}, ${aed.longitude.toStringAsFixed(4)}',
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              style: FilledButton.styleFrom(backgroundColor: AppTheme.navy),
              child: Text(l.isArabic ? 'إغلاق' : 'Close'),
            ),
          ],
        ),
      ),
    ),
  );
}

void showAmbulanceInfoSheet(BuildContext context, AmbulanceResource ambulance) {
  final l = AppLocalizations.of(context);
  final available = ambulance.status == 'AVAILABLE';
  showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF7C3AED).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.airport_shuttle_rounded,
                    color: Color(0xFF7C3AED),
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    ambulance.callSign,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                StatusPill(
                  label: ambulance.status,
                  color: available ? AppTheme.success : AppTheme.blue,
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (ambulance.latitude != null && ambulance.longitude != null)
              _InfoRow(
                label: l.text('location'),
                value:
                    '${ambulance.latitude!.toStringAsFixed(4)}, ${ambulance.longitude!.toStringAsFixed(4)}',
              ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              style: FilledButton.styleFrom(backgroundColor: AppTheme.navy),
              child: Text(l.isArabic ? 'إغلاق' : 'Close'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            label,
            style: const TextStyle(
              color: AppTheme.textMuted,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
        ),
      ],
    ),
  );
}
