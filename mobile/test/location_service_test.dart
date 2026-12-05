import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:smartaid_mobile/core/location/location_service.dart';
import 'package:smartaid_mobile/core/network/api_client.dart';
import 'package:smartaid_mobile/core/storage/token_store.dart';
import 'package:smartaid_mobile/features/emergency/emergency_repository.dart';
import 'package:smartaid_mobile/features/emergency/sos_controller.dart';
import 'package:smartaid_mobile/features/volunteer/volunteer_controller.dart';
import 'package:smartaid_mobile/features/volunteer/volunteer_repository.dart';
import 'package:smartaid_mobile/features/volunteer/volunteer_telemetry_controller.dart';

Position _pos(double lat, double lon, {double accuracy = 8.0}) => Position(
  latitude: lat,
  longitude: lon,
  timestamp: DateTime.utc(2026, 11, 26, 12, 0),
  accuracy: accuracy,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

class _FakeLocationAdapter extends LocationPlatformAdapter {
  _FakeLocationAdapter({
    this.serviceEnabled = true,
    this.permission = LocationPermission.whileInUse,
    this.requestedPermission,
    this.currentPosition,
    this.lastKnownPosition,
    this.throwOnCurrent = false,
    this.stream,
  });

  final bool serviceEnabled;
  final LocationPermission permission;
  final LocationPermission? requestedPermission;
  final Position? currentPosition;
  final Position? lastKnownPosition;
  final bool throwOnCurrent;
  final Stream<Position>? stream;

  @override
  Future<bool> isLocationServiceEnabled() async => serviceEnabled;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async =>
      requestedPermission ?? permission;

  @override
  Future<Position?> getLastKnownPosition() async => lastKnownPosition;

  @override
  Future<Position> getCurrentPosition({
    required LocationSettings locationSettings,
  }) async {
    if (throwOnCurrent || currentPosition == null) {
      throw TimeoutException('GPS timeout');
    }
    return currentPosition!;
  }

  @override
  Stream<Position> getPositionStream({
    required LocationSettings locationSettings,
  }) => stream ?? const Stream.empty();

  @override
  Future<bool> openLocationSettings() async => true;

  @override
  Future<bool> openAppSettings() async => true;
}

class _FakeApiClient extends ApiClient {
  _FakeApiClient() : super(TokenStore(const FlutterSecureStorage()));

  final List<Map<String, dynamic>> postedIncidents = [];
  final List<Map<String, dynamic>> putLocations = [];
  DioException? nextError;

  @override
  Future<Response<T>> post<T>(
    String path, {
    Object? data,
    Options? options,
  }) async {
    if (nextError != null) throw nextError!;
    postedIncidents.add(Map<String, dynamic>.from(data as Map));
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 201,
      data:
          <String, dynamic>{
                'id': '11111111-1111-1111-1111-111111111111',
                'emergencyType': 'MEDICAL',
                'status': 'SEARCHING',
                'priority': 'HIGH',
                'location': {'latitude': 30.1234, 'longitude': 31.4321},
                'createdAt': '2026-11-26T12:00:00Z',
              }
              as T,
    );
  }

  @override
  Future<Response<T>> put<T>(String path, {Object? data}) async {
    if (nextError != null) throw nextError!;
    putLocations.add(Map<String, dynamic>.from(data as Map));
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data:
          <String, dynamic>{
                'verified': true,
                'available': true,
                'certificationValid': true,
                'dispatchEligible': true,
                'skills': ['CPR'],
                'location': data,
              }
              as T,
    );
  }
}

void main() {
  group('LocationService explicit status & zero Cairo fallback', () {
    test(
      'returns serviceDisabled with null position when GPS is off',
      () async {
        final svc = LocationService(
          adapter: _FakeLocationAdapter(serviceEnabled: false),
        );
        final res = await svc.resolveCurrentLocation();
        expect(res.status, LocationStatus.serviceDisabled);
        expect(res.position, isNull);
        expect(res.hasPosition, isFalse);
        expect(res.isServiceDisabled, isTrue);
      },
    );

    test('returns permissionDenied when permission is denied', () async {
      final svc = LocationService(
        adapter: _FakeLocationAdapter(
          permission: LocationPermission.denied,
          requestedPermission: LocationPermission.denied,
        ),
      );
      final res = await svc.resolveCurrentLocation();
      expect(res.status, LocationStatus.permissionDenied);
      expect(res.position, isNull);
      expect(res.isPermissionDenied, isTrue);
    });

    test(
      'returns permissionDeniedForever without fabricating coordinates',
      () async {
        final svc = LocationService(
          adapter: _FakeLocationAdapter(
            permission: LocationPermission.deniedForever,
          ),
        );
        final res = await svc.resolveCurrentLocation();
        expect(res.status, LocationStatus.permissionDeniedForever);
        expect(res.position, isNull);
        expect(res.isPermissionDenied, isTrue);
      },
    );

    test(
      'falls back to lastKnown only when getCurrentPosition fails',
      () async {
        final last = _pos(31.2001, 29.9187, accuracy: 45);
        final svc = LocationService(
          adapter: _FakeLocationAdapter(
            throwOnCurrent: true,
            lastKnownPosition: last,
          ),
        );
        final res = await svc.resolveCurrentLocation();
        expect(res.status, LocationStatus.lastKnown);
        expect(res.isApproximate, isTrue);
        expect(res.position?.latitude, closeTo(31.2001, 1e-4));
        expect(res.position?.longitude, closeTo(29.9187, 1e-4));
      },
    );

    test('returns unavailable when both live and lastKnown fail', () async {
      final svc = LocationService(
        adapter: _FakeLocationAdapter(
          throwOnCurrent: true,
          lastKnownPosition: null,
        ),
      );
      final res = await svc.resolveCurrentLocation();
      expect(res.status, LocationStatus.unavailable);
      expect(res.position, isNull);
    });

    test('returns acquired when live GPS succeeds', () async {
      final live = _pos(30.1234, 31.4321);
      final svc = LocationService(
        adapter: _FakeLocationAdapter(currentPosition: live),
      );
      final res = await svc.resolveCurrentLocation();
      expect(res.status, LocationStatus.acquired);
      expect(res.isExact, isTrue);
      expect(res.position?.latitude, closeTo(30.1234, 1e-4));
    });
  });

  group('SosController explicit location & network failures', () {
    test('throws SosFailureKind.permission on denied permission', () async {
      final container = ProviderContainer(
        overrides: [
          locationServiceProvider.overrideWithValue(
            LocationService(
              adapter: _FakeLocationAdapter(
                permission: LocationPermission.deniedForever,
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(sosControllerProvider.notifier).send();
      final state = container.read(sosControllerProvider);
      expect(state.hasError, isTrue);
      expect((state.error as SosFailure).kind, SosFailureKind.permission);
    });

    test('throws SosFailureKind.location when GPS disabled', () async {
      final container = ProviderContainer(
        overrides: [
          locationServiceProvider.overrideWithValue(
            LocationService(
              adapter: _FakeLocationAdapter(serviceEnabled: false),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(sosControllerProvider.notifier).send();
      final state = container.read(sosControllerProvider);
      expect(state.hasError, isTrue);
      expect((state.error as SosFailure).kind, SosFailureKind.location);
    });

    test(
      'throws SosFailureKind.network on Dio connectionError (never fake incident)',
      () async {
        final fakeApi = _FakeApiClient()
          ..nextError = DioException(
            requestOptions: RequestOptions(path: '/api/incidents'),
            type: DioExceptionType.connectionError,
          );
        final container = ProviderContainer(
          overrides: [
            locationServiceProvider.overrideWithValue(
              LocationService(
                adapter: _FakeLocationAdapter(
                  currentPosition: _pos(30.1234, 31.4321),
                ),
              ),
            ),
            emergencyRepositoryProvider.overrideWithValue(
              EmergencyRepository(fakeApi),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container.read(sosControllerProvider.notifier).send();
        final state = container.read(sosControllerProvider);
        expect(state.hasError, isTrue);
        expect((state.error as SosFailure).kind, SosFailureKind.network);
      },
    );
  });

  group('VolunteerTelemetryController', () {
    test(
      'publishes initial location when active and stops cleanly when inactive',
      () async {
        final streamController = StreamController<Position>.broadcast();
        addTearDown(streamController.close);

        final fakeApi = _FakeApiClient();
        final container = ProviderContainer(
          overrides: [
            locationServiceProvider.overrideWithValue(
              LocationService(
                adapter: _FakeLocationAdapter(
                  currentPosition: _pos(30.1111, 31.2222),
                  stream: streamController.stream,
                ),
              ),
            ),
            volunteerRepositoryProvider.overrideWithValue(
              VolunteerRepository(fakeApi),
            ),
          ],
        );
        addTearDown(container.dispose);

        final sub = container.listen(volunteerTelemetryProvider, (_, _) {});
        addTearDown(sub.close);

        await container
            .read(volunteerTelemetryProvider.notifier)
            .syncDashboardState(shouldTrack: true);

        var state = container.read(volunteerTelemetryProvider);
        expect(state.isTracking, isTrue);
        expect(state.updatesSent, 1);
        expect(fakeApi.putLocations.length, 1);
        expect(fakeApi.putLocations.first['latitude'], closeTo(30.1111, 1e-4));

        // Within 15s throttle window, even another emission should be ignored
        streamController.add(_pos(30.5000, 31.5000));
        await Future<void>.delayed(Duration.zero);
        expect(fakeApi.putLocations.length, 1);

        await container
            .read(volunteerTelemetryProvider.notifier)
            .syncDashboardState(shouldTrack: false);
        state = container.read(volunteerTelemetryProvider);
        expect(state.isTracking, isFalse);
      },
    );
  });
}
