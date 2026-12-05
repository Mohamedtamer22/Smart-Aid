import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

/// Explicit outcome of resolving the device location.
enum LocationStatus {
  acquired,
  lastKnown,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  unavailable,
}

/// Structured location lookup result with explicit status (no silent fake coordinates).
class LocationResult {
  const LocationResult({
    required this.status,
    this.position,
    this.errorMessage,
  });

  final LocationStatus status;
  final Position? position;
  final String? errorMessage;

  bool get hasPosition => position != null;
  bool get isExact => status == LocationStatus.acquired;
  bool get isApproximate => status == LocationStatus.lastKnown;
  bool get isPermissionDenied =>
      status == LocationStatus.permissionDenied ||
      status == LocationStatus.permissionDeniedForever;
  bool get isServiceDisabled => status == LocationStatus.serviceDisabled;
}

/// Thin platform wrapper so [LocationService] can be unit-tested without platform channels.
abstract class LocationPlatformAdapter {
  const LocationPlatformAdapter();

  Future<bool> isLocationServiceEnabled();
  Future<LocationPermission> checkPermission();
  Future<LocationPermission> requestPermission();
  Future<Position?> getLastKnownPosition();
  Future<Position> getCurrentPosition({
    required LocationSettings locationSettings,
  });
  Stream<Position> getPositionStream({
    required LocationSettings locationSettings,
  });
  Future<bool> openLocationSettings();
  Future<bool> openAppSettings();
}

class GeolocatorPlatformAdapter extends LocationPlatformAdapter {
  const GeolocatorPlatformAdapter();

  @override
  Future<bool> isLocationServiceEnabled() =>
      Geolocator.isLocationServiceEnabled();

  @override
  Future<LocationPermission> checkPermission() => Geolocator.checkPermission();

  @override
  Future<LocationPermission> requestPermission() =>
      Geolocator.requestPermission();

  @override
  Future<Position?> getLastKnownPosition() => Geolocator.getLastKnownPosition();

  @override
  Future<Position> getCurrentPosition({
    required LocationSettings locationSettings,
  }) => Geolocator.getCurrentPosition(locationSettings: locationSettings);

  @override
  Stream<Position> getPositionStream({
    required LocationSettings locationSettings,
  }) => Geolocator.getPositionStream(locationSettings: locationSettings);

  @override
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();
}

/// High-precision Location Service returning explicit [LocationResult] states
/// without silently substituting fake coordinates.
class LocationService {
  const LocationService({this.adapter = const GeolocatorPlatformAdapter()});

  final LocationPlatformAdapter adapter;

  Future<bool> isServiceEnabled() => adapter.isLocationServiceEnabled();

  Future<LocationPermission> checkPermission() => adapter.checkPermission();

  Future<LocationPermission> requestPermission() => adapter.requestPermission();

  Future<bool> openLocationSettings() async {
    try {
      return await adapter.openLocationSettings();
    } catch (_) {
      return false;
    }
  }

  Future<bool> openAppSettings() async {
    try {
      return await adapter.openAppSettings();
    } catch (_) {
      return false;
    }
  }

  /// Resolves the current GPS position with explicit status reporting.
  /// Never fabricates fallback coordinates on permission denial or disabled GPS.
  Future<LocationResult> resolveCurrentLocation({
    Duration timeLimit = const Duration(seconds: 12),
    bool requestPermissionIfNeeded = true,
  }) async {
    if (adapter is GeolocatorPlatformAdapter &&
        !kIsWeb &&
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return const LocationResult(status: LocationStatus.unavailable);
    }
    bool enabled;
    try {
      enabled = await adapter.isLocationServiceEnabled();
    } on MissingPluginException {
      return const LocationResult(status: LocationStatus.unavailable);
    } on UnimplementedError {
      return const LocationResult(status: LocationStatus.unavailable);
    } catch (_) {
      return const LocationResult(status: LocationStatus.unavailable);
    }

    if (!enabled) {
      return const LocationResult(status: LocationStatus.serviceDisabled);
    }

    LocationPermission permission;
    try {
      permission = await adapter.checkPermission();
      if (permission == LocationPermission.denied &&
          requestPermissionIfNeeded) {
        permission = await adapter.requestPermission();
      }
    } on MissingPluginException {
      return const LocationResult(status: LocationStatus.unavailable);
    } on UnimplementedError {
      return const LocationResult(status: LocationStatus.unavailable);
    } catch (_) {
      return const LocationResult(status: LocationStatus.permissionDenied);
    }

    if (permission == LocationPermission.denied) {
      return const LocationResult(status: LocationStatus.permissionDenied);
    }
    if (permission == LocationPermission.deniedForever) {
      return const LocationResult(
        status: LocationStatus.permissionDeniedForever,
      );
    }

    try {
      final position = await adapter.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: timeLimit,
        ),
      );
      return LocationResult(
        status: LocationStatus.acquired,
        position: position,
      );
    } catch (_) {
      try {
        final lastKnown = await adapter.getLastKnownPosition();
        if (lastKnown != null) {
          return LocationResult(
            status: LocationStatus.lastKnown,
            position: lastKnown,
          );
        }
      } catch (_) {}
      return const LocationResult(status: LocationStatus.unavailable);
    }
  }

  /// Legacy helper returning `Position?` (`null` when unavailable/denied/disabled).
  Future<Position?> getExactCurrentPosition({
    Duration timeLimit = const Duration(seconds: 12),
  }) async {
    final result = await resolveCurrentLocation(timeLimit: timeLimit);
    return result.position;
  }

  /// Provides a throttled/distance-filtered location stream for live map & volunteer telemetry.
  Stream<Position> positionStream({int distanceFilterMeters = 25}) {
    if (adapter is GeolocatorPlatformAdapter &&
        !kIsWeb &&
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return const Stream.empty();
    }
    final LocationSettings settings =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: distanceFilterMeters,
            intervalDuration: const Duration(seconds: 10),
          )
        : LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: distanceFilterMeters,
          );
    return adapter.getPositionStream(locationSettings: settings);
  }

  static double distanceBetweenMeters(
    double startLat,
    double startLon,
    double endLat,
    double endLon,
  ) => Geolocator.distanceBetween(startLat, startLon, endLat, endLon);
}

final locationServiceProvider = Provider<LocationService>(
  (ref) => const LocationService(),
);

class UserLocationNotifier extends AsyncNotifier<LocationResult> {
  @override
  FutureOr<LocationResult> build() async {
    final service = ref.read(locationServiceProvider);
    return service.resolveCurrentLocation(
      timeLimit: const Duration(seconds: 6),
      requestPermissionIfNeeded: false,
    );
  }

  Future<LocationResult> refreshLocation({
    bool requestPermission = true,
  }) async {
    state = const AsyncLoading();
    final service = ref.read(locationServiceProvider);
    final result = await service.resolveCurrentLocation(
      timeLimit: const Duration(seconds: 10),
      requestPermissionIfNeeded: requestPermission,
    );
    state = AsyncData(result);
    return result;
  }
}

final userLocationProvider =
    AsyncNotifierProvider<UserLocationNotifier, LocationResult>(
      UserLocationNotifier.new,
    );
