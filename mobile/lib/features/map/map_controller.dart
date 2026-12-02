import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/location/location_service.dart';
import '../../core/network/api_client.dart';
import '../auth/auth_controller.dart';
import 'map_models.dart';
import 'map_repository.dart';

final mapRepositoryProvider = Provider<MapRepository>(
  (ref) => MapRepository(ref.read(apiClientProvider)),
);

class LiveMapState {
  const LiveMapState({
    required this.filter,
    required this.feed,
    this.userLat,
    this.userLon,
    this.isRefreshing = false,
  });

  final MapFilterState filter;
  final AsyncValue<MapFeed> feed;
  final double? userLat;
  final double? userLon;
  final bool isRefreshing;

  LiveMapState copyWith({
    MapFilterState? filter,
    AsyncValue<MapFeed>? feed,
    double? userLat,
    double? userLon,
    bool? isRefreshing,
  }) => LiveMapState(
    filter: filter ?? this.filter,
    feed: feed ?? this.feed,
    userLat: userLat ?? this.userLat,
    userLon: userLon ?? this.userLon,
    isRefreshing: isRefreshing ?? this.isRefreshing,
  );
}

class LiveMapController extends Notifier<LiveMapState> {
  Timer? _debounce;
  Timer? _pollTimer;
  bool _disposed = false;

  @override
  LiveMapState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _debounce?.cancel();
      _pollTimer?.cancel();
    });
    final session = ref.watch(sessionControllerProvider).value;
    final initialFilter = MapFilterState.forRoles(session?.roles ?? const []);
    final initialLoc = ref.read(userLocationProvider).value?.position;

    Future.microtask(() {
      if (!_disposed) {
        refresh();
      }
    });
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      _pollTimer = Timer.periodic(const Duration(seconds: 8), (_) {
        if (!_disposed && !state.isRefreshing) {
          refresh();
        }
      });
    }
    return LiveMapState(
      filter: initialFilter,
      feed: const AsyncLoading(),
      userLat: initialLoc?.latitude,
      userLon: initialLoc?.longitude,
    );
  }

  void applyFilter(MapFilterState nextFilter, {bool immediate = false}) {
    if (_disposed) return;
    state = state.copyWith(filter: nextFilter);
    _debounce?.cancel();
    if (immediate) {
      refresh();
    } else {
      _debounce = Timer(const Duration(milliseconds: 250), () {
        if (!_disposed) refresh();
      });
    }
  }

  void updateUserCenter(double lat, double lon, {bool refreshFeed = false}) {
    if (_disposed) return;
    state = state.copyWith(userLat: lat, userLon: lon);
    if (refreshFeed) {
      refresh();
    }
  }

  Future<void> refresh() async {
    if (_disposed) return;
    final currentFeed = state.feed;
    state = state.copyWith(
      isRefreshing: currentFeed.hasValue,
      feed: currentFeed.hasValue ? currentFeed : const AsyncLoading(),
    );
    try {
      final repo = ref.read(mapRepositoryProvider);
      final data = await repo.fetchFeed(
        state.filter,
        lat: state.userLat,
        lon: state.userLon,
      );
      if (_disposed) return;
      state = state.copyWith(feed: AsyncData(data), isRefreshing: false);
    } catch (error, stack) {
      if (_disposed) return;
      state = state.copyWith(
        feed: AsyncError(error, stack),
        isRefreshing: false,
      );
    }
  }
}

final liveMapControllerProvider =
    NotifierProvider.autoDispose<LiveMapController, LiveMapState>(
      LiveMapController.new,
    );
