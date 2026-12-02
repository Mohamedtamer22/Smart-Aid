import 'package:dio/dio.dart';
import '../../core/network/api_client.dart';
import 'map_models.dart';

class MapRepository {
  MapRepository(this._api);
  final ApiClient _api;

  Future<MapFeed> fetchFeed(
    MapFilterState filter, {
    double? lat,
    double? lon,
  }) async {
    final uri = Uri(
      path: '/api/map/feed',
      queryParameters: filter.toQueryParameters(lat: lat, lon: lon),
    );
    try {
      final response = await _api.get<Map<String, dynamic>>(uri.toString());
      return MapFeed.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }
}
