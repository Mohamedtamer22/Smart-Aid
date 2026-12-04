import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_client.dart';
import 'notifications_repository.dart';

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
  (ref) => NotificationsRepository(ref.read(apiClientProvider)),
);

class NotificationsController extends AsyncNotifier<List<AppNotification>> {
  @override
  Future<List<AppNotification>> build() async =>
      ref.read(notificationsRepositoryProvider).all();

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(notificationsRepositoryProvider).all(),
    );
  }

  Future<void> markRead(String id) async {
    final previous = state.value;
    if (previous != null) {
      state = AsyncData([
        for (final item in previous)
          if (item.id == id) item.copyWith(read: true) else item,
      ]);
    }
    try {
      await ref.read(notificationsRepositoryProvider).markRead(id);
    } catch (_) {
      if (previous != null) {
        state = AsyncData(previous);
      }
      rethrow;
    }
  }

  Future<void> markAllRead() async {
    final previous = state.value;
    if (previous != null) {
      state = AsyncData([
        for (final item in previous) item.copyWith(read: true),
      ]);
    }
    try {
      await ref.read(notificationsRepositoryProvider).markAllRead();
    } catch (_) {
      if (previous != null) {
        state = AsyncData(previous);
      }
      rethrow;
    }
  }

  void upsertRealtime(AppNotification incoming) {
    final current = state.value ?? const <AppNotification>[];
    final idx = current.indexWhere((n) => n.id == incoming.id);
    if (idx >= 0) {
      final updated = [...current];
      updated[idx] = incoming;
      state = AsyncData(updated);
    } else {
      state = AsyncData([incoming, ...current]);
    }
  }
}

final notificationsProvider =
    AsyncNotifierProvider<NotificationsController, List<AppNotification>>(
      NotificationsController.new,
    );

final unreadNotificationsCountProvider = Provider<int>((ref) {
  final list = ref.watch(notificationsProvider).value;
  if (list == null) return 0;
  return list.where((n) => !n.read).length;
});

class NotificationPreferencesController
    extends AsyncNotifier<NotificationPreferences> {
  @override
  FutureOr<NotificationPreferences> build() async {
    try {
      return await ref.read(notificationsRepositoryProvider).getPreferences();
    } on ApiFailure {
      return const NotificationPreferences();
    }
  }

  Future<NotificationPreferences> save(NotificationPreferences next) async {
    final saved = await ref
        .read(notificationsRepositoryProvider)
        .updatePreferences(next);
    state = AsyncData(saved);
    return saved;
  }
}

final notificationPreferencesProvider =
    AsyncNotifierProvider<
      NotificationPreferencesController,
      NotificationPreferences
    >(NotificationPreferencesController.new);
