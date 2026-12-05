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

  Future<MapRouteResult> fetchRoute({
    required double fromLat,
    required double fromLon,
    required double toLat,
    required double toLon,
    String profile = 'driving',
  }) async {
    final uri = Uri(
      path: '/api/map/route',
      queryParameters: {
        'fromLat': fromLat.toStringAsFixed(6),
        'fromLon': fromLon.toStringAsFixed(6),
        'toLat': toLat.toStringAsFixed(6),
        'toLon': toLon.toStringAsFixed(6),
        'profile': profile,
      },
    );
    try {
      final response = await _api.get<Map<String, dynamic>>(uri.toString());
      return MapRouteResult.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }
}
