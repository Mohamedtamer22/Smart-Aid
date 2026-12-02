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
          if (item.id == id)
            AppNotification(
              id: item.id,
              type: item.type,
              read: true,
              createdAt: item.createdAt,
            )
          else
            item,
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
}

final notificationsProvider =
    AsyncNotifierProvider<NotificationsController, List<AppNotification>>(
      NotificationsController.new,
    );
