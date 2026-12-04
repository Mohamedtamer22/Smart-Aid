import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/notifications/realtime_notification_coordinator.dart';
import '../../core/theme/app_theme.dart';
import '../../features/notifications/notifications_controller.dart';
import '../../features/notifications/notifications_page.dart';

class NotificationBellButton extends ConsumerWidget {
  const NotificationBellButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(realtimeNotificationCoordinatorProvider);
    final unread = ref.watch(unreadNotificationsCountProvider);
    final l = AppLocalizations.of(context);
    return IconButton(
      tooltip: l.text('notifications'),
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const NotificationsPage()),
      ),
      icon: Badge(
        isLabelVisible: unread > 0,
        backgroundColor: AppTheme.emergencyRed,
        label: Text(
          unread > 99 ? '99+' : '$unread',
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        child: const Icon(Icons.notifications_none_rounded),
      ),
    );
  }
}
