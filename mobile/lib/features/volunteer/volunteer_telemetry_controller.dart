import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/location/location_service.dart';
import 'volunteer_controller.dart';

class VolunteerTelemetryState {
  const VolunteerTelemetryState({
    this.isTracking = false,
    this.lastSentAt,
    this.updatesSent = 0,
  });

  final bool isTracking;
  final DateTime? lastSentAt;
  final int updatesSent;

  VolunteerTelemetryState copyWith({
    bool? isTracking,
    DateTime? lastSentAt,
    int? updatesSent,
  }) => VolunteerTelemetryState(
    isTracking: isTracking ?? this.isTracking,
    lastSentAt: lastSentAt ?? this.lastSentAt,
    updatesSent: updatesSent ?? this.updatesSent,
  );
}

/// Publishes throttled (`>= 15s`, `>= 25m`) volunteer GPS coordinates to
/// `PUT /api/volunteers/me/location` strictly while the volunteer is
/// `available` or has an `activeMission`. Never logs raw coordinates or PII.
class VolunteerTelemetryController extends Notifier<VolunteerTelemetryState> {
  static const Duration minUpdateInterval = Duration(seconds: 15);
  static const double minDistanceMeters = 25.0;

  StreamSubscription<Position>? _subscription;
  double? _lastSentLat;
  double? _lastSentLon;
  DateTime? _lastSentAt;
  bool _sending = false;
  bool _disposed = false;

  @override
  VolunteerTelemetryState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _stopTracking();
    });
    return const VolunteerTelemetryState();
  }

  Future<void> syncDashboardState({required bool shouldTrack}) async {
    if (_disposed) return;
    if (shouldTrack && !state.isTracking) {
      await _startTracking();
    } else if (!shouldTrack && state.isTracking) {
      await _stopTracking();
    }
  }

  Future<void> _startTracking() async {
    if (_disposed || _subscription != null) return;
    final locationService = ref.read(locationServiceProvider);
    try {
      final initial = await locationService.resolveCurrentLocation(
        timeLimit: const Duration(seconds: 6),
        requestPermissionIfNeeded: false,
      );
      if (_disposed) return;
      if (initial.isPermissionDenied || initial.isServiceDisabled) {
        return;
      }
      if (initial.hasPosition) {
        await _maybePublishPosition(initial.position!);
      }
      if (_disposed) return;
      _subscription = locationService
          .positionStream(distanceFilterMeters: minDistanceMeters.toInt())
          .listen(
            (position) {
              if (!_disposed) {
                _maybePublishPosition(position);
              }
            },
            onError: (_) {},
            cancelOnError: false,
          );
      state = state.copyWith(isTracking: true);
    } catch (_) {
      await _stopTracking();
    }
  }

  Future<void> _stopTracking() async {
    final sub = _subscription;
    _subscription = null;
    if (sub != null) {
      await sub.cancel();
    }
    if (!_disposed && state.isTracking) {
      state = state.copyWith(isTracking: false);
    }
  }

  Future<void> _maybePublishPosition(Position position) async {
    if (_disposed || _sending) return;
    final now = DateTime.now().toUtc();
    if (_lastSentAt != null &&
        now.difference(_lastSentAt!) < minUpdateInterval) {
      return;
    }
    if (_lastSentLat != null && _lastSentLon != null) {
      final moved = LocationService.distanceBetweenMeters(
        _lastSentLat!,
        _lastSentLon!,
        position.latitude,
        position.longitude,
      );
      if (moved < minDistanceMeters) {
        return;
      }
    }

    _sending = true;
    try {
      await ref
          .read(volunteerRepositoryProvider)
          .updateLocation(position.latitude, position.longitude);
      _lastSentLat = position.latitude;
      _lastSentLon = position.longitude;
      _lastSentAt = now;
      if (!_disposed) {
        state = state.copyWith(
          lastSentAt: now,
          updatesSent: state.updatesSent + 1,
        );
      }
    } catch (_) {
      // Transient telemetry errors must not crash the volunteer dashboard.
    } finally {
      _sending = false;
    }
  }
}

final volunteerTelemetryProvider =
    NotifierProvider.autoDispose<
      VolunteerTelemetryController,
      VolunteerTelemetryState
    >(VolunteerTelemetryController.new);
