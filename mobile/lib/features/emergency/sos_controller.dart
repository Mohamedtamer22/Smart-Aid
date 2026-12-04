import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/location/location_service.dart';
import '../../core/network/api_client.dart';
import 'emergency_repository.dart';

final emergencyRepositoryProvider = Provider<EmergencyRepository>(
  (ref) => EmergencyRepository(ref.read(apiClientProvider)),
);
final sosControllerProvider =
    AsyncNotifierProvider<SosController, EmergencyIncident?>(SosController.new);

class SosFailure implements Exception {
  const SosFailure(this.kind);
  final SosFailureKind kind;
}

enum SosFailureKind { permission, location, network }

class SosController extends AsyncNotifier<EmergencyIncident?> {
  String? _pendingIdempotencyKey;
  String? _lastPayloadSignature;

  String? get debugPendingIdempotencyKey => _pendingIdempotencyKey;

  @override
  FutureOr<EmergencyIncident?> build() => null;

  Future<void> send({
    EmergencyTriage? triage,
    String emergencyType = 'MEDICAL',
    String? notes,
  }) async {
    final normalizedType = emergencyType.trim().isEmpty
        ? 'MEDICAL'
        : emergencyType.trim().toUpperCase();
    final normalizedNotes = notes?.trim() ?? '';
    final payloadSig = jsonEncode({
      'emergencyType': normalizedType,
      'notes': normalizedNotes,
      'triage': triage?.toJson() ?? const <String, bool?>{},
    });

    if (_pendingIdempotencyKey != null &&
        _lastPayloadSignature != null &&
        _lastPayloadSignature != payloadSig) {
      _pendingIdempotencyKey = _newIdempotencyKey();
    }
    _lastPayloadSignature = payloadSig;

    state = const AsyncLoading();
    try {
      final locationService = ref.read(locationServiceProvider);
      final locationResult = await locationService.resolveCurrentLocation(
        timeLimit: const Duration(seconds: 10),
      );

      if (locationResult.isPermissionDenied) {
        throw const SosFailure(SosFailureKind.permission);
      }
      final position = locationResult.position;
      if (position == null) {
        throw const SosFailure(SosFailureKind.location);
      }

      // Keep the key for an uncertain network retry with identical payload.
      // Payload changes regenerate the key to prevent 409 IDEMPOTENCY_KEY_REUSED.
      final idempotencyKey = _pendingIdempotencyKey ??= _newIdempotencyKey();
      final incident = await ref
          .read(emergencyRepositoryProvider)
          .createManual(
            position.latitude,
            position.longitude,
            triage: triage,
            emergencyType: normalizedType,
            notes: normalizedNotes.isEmpty ? null : normalizedNotes,
            idempotencyKey: idempotencyKey,
          );
      _pendingIdempotencyKey = null;
      _lastPayloadSignature = null;
      state = AsyncData(incident);
    } on SosFailure catch (failure, stack) {
      state = AsyncError(failure, stack);
    } on ApiFailure catch (_, stack) {
      state = AsyncError(const SosFailure(SosFailureKind.network), stack);
    } on TimeoutException catch (_, stack) {
      state = AsyncError(const SosFailure(SosFailureKind.network), stack);
    } catch (_, stack) {
      state = AsyncError(const SosFailure(SosFailureKind.network), stack);
    }
  }

  void reset() {
    _pendingIdempotencyKey = null;
    _lastPayloadSignature = null;
    state = const AsyncData(null);
  }

  String _newIdempotencyKey() {
    final bytes = List<int>.generate(24, (_) => Random.secure().nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }
}
