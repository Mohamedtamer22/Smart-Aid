import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_widgets.dart';
import '../auth/auth_controller.dart';
import '../disaster/disaster_management_page.dart';
import '../emergency/active_emergency_page.dart';
import '../emergency/sos_controller.dart';
import '../ems/ems_dashboard_page.dart';
import '../healthcare/connected_healthcare_page.dart';
import '../healthcare/organization_portal_page.dart';
import '../incidents/incidents_page.dart';
import '../map/live_map_page.dart';
import 'notification_preferences_page.dart';
import 'notifications_controller.dart';
import 'notifications_repository.dart';

class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  String? _selectedCategory;

  Future<void> _openNotification(AppNotification item) async {
    if (!item.read) {
      ref.read(notificationsProvider.notifier).markRead(item.id).catchError((_) {});
    }
    final route = (item.actionRoute ?? '').toLowerCase();
    final entityType = (item.entityType ?? '').toUpperCase();
    final entityId = item.entityId;
    final session = ref.read(sessionControllerProvider).value;

    if (route.contains('/disaster') || entityType == 'DISASTER') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const DisasterManagementPage()),
      );
      return;
    }

    if ((route.contains('/incidents') || entityType == 'INCIDENT') &&
        entityId != null &&
        entityId.isNotEmpty) {
      try {
        final detail = await ref
            .read(emergencyRepositoryProvider)
            .detail(entityId);
        if (!mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ActiveEmergencyPage(incident: detail.incident),
          ),
        );
        return;
      } catch (_) {
        if (!mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const IncidentsPage()),
        );
        return;
      }
    }

    if (route.contains('/map')) {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const LiveMapPage()));
      return;
    }

    if (route.contains('/portals/') && session != null) {
      if (route.contains('/ems')) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => EmsDashboardPage(session: session),
          ),
        );
      } else {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => OrganizationPortalPage(session: session),
          ),
        );
      }
      return;
    }

    if (route.contains('healthcare') ||
        route.contains('pharmacy') ||
        route.contains('blood') ||
        route.contains('lab') ||
        route.contains('provider') ||
        entityType.contains('BLOOD') ||
        entityType.contains('MEDICINE') ||
        entityType.contains('LAB') ||
        entityType.contains('PROVIDER')) {
      final initialTab = (route.contains('blood') || entityType.contains('BLOOD'))
          ? 1
          : (route.contains('lab') || entityType.contains('LAB'))
          ? 2
          : (route.contains('provider') || entityType.contains('PROVIDER'))
          ? 3
          : 0;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ConnectedHealthcarePage(initialTab: initialTab),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final data = ref.watch(notificationsProvider);
    final hasUnread = (data.value ?? const []).any((n) => !n.read);

    return Scaffold(
      appBar: AppBar(
        title: Text(l.text('notifications')),
        actions: [
          if (hasUnread)
            IconButton(
              tooltip: l.text('markAllRead'),
              icon: const Icon(Icons.done_all_rounded),
              onPressed: () =>
                  ref.read(notificationsProvider.notifier).markAllRead(),
            ),
          IconButton(
            tooltip: l.text('notificationPreferences'),
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const NotificationPreferencesPage(),
              ),
            ),
          ),
        ],
      ),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => PageFailure(
          title: l.text('notifications'),
          message: l.text('networkError'),
          retryLabel: l.text('retry'),
          onRetry: () => ref.read(notificationsProvider.notifier).refresh(),
        ),
        data: (items) {
          final filtered = _selectedCategory == null
              ? items
              : items
                    .where(
                      (n) =>
                          (n.category ?? '').toUpperCase() ==
                          _selectedCategory,
                    )
                    .toList();
          if (items.isEmpty) {
            return EmptyState(
              icon: Icons.notifications_none_rounded,
              title: l.text('noNotificationsTitle'),
              message: l.text('noNotificationsMessage'),
            );
          }
          return QaPageFrame(
            child: Column(
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: Text(l.text('allCategories')),
                        selected: _selectedCategory == null,
                        onSelected: (_) =>
                            setState(() => _selectedCategory = null),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(l.text('catEmergency')),
                        selected: _selectedCategory == 'EMERGENCY',
                        onSelected: (_) =>
                            setState(() => _selectedCategory = 'EMERGENCY'),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(l.text('catHealthcare')),
                        selected: _selectedCategory == 'HEALTHCARE',
                        onSelected: (_) =>
                            setState(() => _selectedCategory = 'HEALTHCARE'),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(l.text('catSystem')),
                        selected: _selectedCategory == 'SYSTEM',
                        onSelected: (_) =>
                            setState(() => _selectedCategory = 'SYSTEM'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: filtered.isEmpty
                      ? EmptyState(
                          icon: Icons.notifications_none_rounded,
                          title: l.text('noNotificationsTitle'),
                          message: l.text('noNotificationsMessage'),
                        )
                      : RefreshIndicator(
                          onRefresh: () async =>
                              ref.read(notificationsProvider.notifier).refresh(),
                          child: ListView.separated(
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, index) => _NotificationTile(
                              notification: filtered[index],
                              onOpen: () => _openNotification(filtered[index]),
                            ),
                          ),
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.notification,
    required this.onOpen,
  });
  final AppNotification notification;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final date = MaterialLocalizations.of(
      context,
    ).formatMediumDate(notification.createdAt.toLocal());
    final title = (notification.title != null && notification.title!.isNotEmpty)
        ? notification.title!
        : _label(l, notification.type);

    return QaCard(
      color: notification.read ? null : AppTheme.blue.withValues(alpha: .06),
      child: InkWell(
        onTap: onOpen,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              _icon(notification.type),
              color: notification.read
                  ? Theme.of(context).colorScheme.outline
                  : AppTheme.blue,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (notification.body != null &&
                      notification.body!.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      notification.body!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(date, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            if (!notification.read)
              const SizedBox(
                width: 9,
                height: 9,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppTheme.blue,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  IconData _icon(String type) {
    if (type.contains('EMERGENCY') || type.contains('SOS') || type.contains('DISASTER')) {
      return Icons.emergency_outlined;
    }
    if (type.contains('BLOOD')) return Icons.bloodtype_outlined;
    if (type.contains('MEDICINE') || type.contains('PHARMACY')) {
      return Icons.local_pharmacy_outlined;
    }
    if (type.contains('LAB')) return Icons.science_outlined;
    if (type.contains('HOSPITAL')) return Icons.local_hospital_outlined;
    if (type.contains('RESPONDER') || type.contains('VOLUNTEER')) {
      return Icons.volunteer_activism_outlined;
    }
    return Icons.notifications_outlined;
  }

  String _label(AppLocalizations l, String type) => switch (type) {
    'EMERGENCY_ALERT' => l.text('notificationEmergencyAlert'),
    'RESPONDER_ASSIGNED' => l.text('notificationResponderAssigned'),
    'INCIDENT_ACCEPTED' => l.text('notificationIncidentAccepted'),
    'AMBULANCE_ASSIGNED' => l.text('notificationAmbulanceAssigned'),
    'HOSPITAL_RECOMMENDED' => l.text('notificationHospitalRecommended'),
    'STATUS_CHANGED' => l.text('notificationStatusChanged'),
    _ => l.text('notificationSystem'),
  };
}
