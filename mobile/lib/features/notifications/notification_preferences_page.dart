import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/notifications/local_notification_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_widgets.dart';
import 'notifications_controller.dart';
import 'notifications_repository.dart';

class NotificationPreferencesPage extends ConsumerStatefulWidget {
  const NotificationPreferencesPage({super.key});

  @override
  ConsumerState<NotificationPreferencesPage> createState() =>
      _NotificationPreferencesPageState();
}

class _NotificationPreferencesPageState
    extends ConsumerState<NotificationPreferencesPage> {
  NotificationPreferences? _draft;
  bool _saving = false;

  Future<void> _save(NotificationPreferences next) async {
    setState(() {
      _draft = next;
      _saving = true;
    });
    final l = AppLocalizations.of(context);
    try {
      await ref.read(notificationPreferencesProvider.notifier).save(next);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('preferencesSaved'))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.text('networkError'))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final prefsAsync = ref.watch(notificationPreferencesProvider);
    final prefs = _draft ?? prefsAsync.value ?? const NotificationPreferences();

    return Scaffold(
      appBar: AppBar(title: Text(l.text('notificationPreferences'))),
      body: QaPageFrame(
        child: ListView(
          children: [
            QaCard(
              color: AppTheme.sky,
              borderColor: AppTheme.blue.withValues(alpha: 0.25),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.notifications_active_outlined,
                    color: AppTheme.blue,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.text('fcmSandboxStatus'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.navy,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'FCM: ${PushMessagingGuard.mode} · Channels: emergency_critical, care_updates, system_alerts',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            QaCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    title: Text(l.text('pushNotifications')),
                    value: prefs.pushEnabled,
                    onChanged: _saving
                        ? null
                        : (v) => _save(prefs.copyWith(pushEnabled: v)),
                  ),
                  const Divider(height: 1),
                  SwitchListTile.adaptive(
                    title: Text(l.text('emergencySound')),
                    value: prefs.emergencySoundEnabled,
                    onChanged: _saving
                        ? null
                        : (v) =>
                              _save(prefs.copyWith(emergencySoundEnabled: v)),
                  ),
                  const Divider(height: 1),
                  SwitchListTile.adaptive(
                    title: Text(l.text('emergencyVibration')),
                    value: prefs.emergencyVibrationEnabled,
                    onChanged: _saving
                        ? null
                        : (v) => _save(
                            prefs.copyWith(emergencyVibrationEnabled: v),
                          ),
                  ),
                  const Divider(height: 1),
                  SwitchListTile.adaptive(
                    title: Text(l.text('quietHours')),
                    subtitle: Text(
                      '${prefs.quietHoursStart ?? '22:00'} – ${prefs.quietHoursEnd ?? '07:00'}',
                    ),
                    value: prefs.quietHoursEnabled,
                    onChanged: _saving
                        ? null
                        : (v) => _save(prefs.copyWith(quietHoursEnabled: v)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SectionHeader(title: l.text('catHealthcare')),
            const SizedBox(height: 10),
            QaCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    title: Text(l.text('bloodAlerts')),
                    value: prefs.bloodDonationAlertsEnabled,
                    onChanged: _saving
                        ? null
                        : (v) => _save(
                            prefs.copyWith(bloodDonationAlertsEnabled: v),
                          ),
                  ),
                  const Divider(height: 1),
                  SwitchListTile.adaptive(
                    title: Text(l.text('pharmacyAlerts')),
                    value: prefs.pharmacyAlertsEnabled,
                    onChanged: _saving
                        ? null
                        : (v) =>
                              _save(prefs.copyWith(pharmacyAlertsEnabled: v)),
                  ),
                  const Divider(height: 1),
                  SwitchListTile.adaptive(
                    title: Text(l.text('labAlerts')),
                    value: prefs.labAlertsEnabled,
                    onChanged: _saving
                        ? null
                        : (v) => _save(prefs.copyWith(labAlertsEnabled: v)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
