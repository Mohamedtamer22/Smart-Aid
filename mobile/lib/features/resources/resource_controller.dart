import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_client.dart';
import 'resource_repository.dart';

final resourceRepositoryProvider = Provider<ResourceRepository>(
  (ref) => ResourceRepository(ref.read(apiClientProvider)),
);

class VerifiedHospitalsNotifier extends AsyncNotifier<List<HospitalResource>> {
  @override
  Future<List<HospitalResource>> build() async =>
      ref.read(resourceRepositoryProvider).verifiedHospitals();

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(resourceRepositoryProvider).verifiedHospitals(),
    );
  }
}

final verifiedHospitalsProvider =
    AsyncNotifierProvider<VerifiedHospitalsNotifier, List<HospitalResource>>(
      VerifiedHospitalsNotifier.new,
    );

class VerifiedAedsNotifier extends AsyncNotifier<List<AedResource>> {
  @override
  Future<List<AedResource>> build() async =>
      ref.read(resourceRepositoryProvider).verifiedAeds();

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(resourceRepositoryProvider).verifiedAeds(),
    );
  }
}

final verifiedAedsProvider =
    AsyncNotifierProvider<VerifiedAedsNotifier, List<AedResource>>(
      VerifiedAedsNotifier.new,
    );

class AmbulancesNotifier extends AsyncNotifier<List<AmbulanceResource>> {
  @override
  Future<List<AmbulanceResource>> build() async =>
      ref.read(resourceRepositoryProvider).ambulances();

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(resourceRepositoryProvider).ambulances(),
    );
  }
}

final ambulancesProvider =
    AsyncNotifierProvider<AmbulancesNotifier, List<AmbulanceResource>>(
      AmbulancesNotifier.new,
    );
