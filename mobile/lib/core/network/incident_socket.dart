import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stomp_dart_client/stomp_dart_client.dart';
import '../config/app_config.dart';
import '../storage/token_store.dart';
import 'api_client.dart';

final incidentSocketProvider = Provider<IncidentSocket>(
  (ref) => IncidentSocket(tokenStore: ref.read(tokenStoreProvider)),
);

/// Authenticated STOMP transport for confirmed incident updates, user notifications,
/// and disaster broadcasts. Refreshes expired JWTs dynamically in `beforeConnect`
/// and relies on REST resync after every connect/reconnect.
class IncidentSocket {
  factory IncidentSocket({TokenStore? tokenStore, Dio? refreshClient}) =>
      IncidentSocket._(
        tokenStore: tokenStore,
        refreshClient: refreshClient,
      );

  IncidentSocket._({this._tokenStore, this._refreshClient});

  final TokenStore? _tokenStore;
  final Dio? _refreshClient;

  static String wsEndpoint() => Uri.parse(AppConfig.apiBaseUrl)
      .replace(
        scheme: AppConfig.apiBaseUrl.startsWith('https') ? 'wss' : 'ws',
        path: '/ws',
      )
      .toString();

  static String? extractUserId(String? jwt) {
    if (jwt == null || jwt.isEmpty) return null;
    final parts = jwt.split('.');
    if (parts.length < 2) return null;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final map = jsonDecode(utf8.decode(base64Url.decode(normalized)));
      if (map is Map<String, dynamic>) {
        final sub = map['sub']?.toString();
        if (sub != null && sub.isNotEmpty) return sub;
      }
    } catch (_) {}
    return null;
  }

  static bool isJwtExpiredOrExpiring(
    String jwt, {
    Duration skew = const Duration(seconds: 30),
    DateTime? now,
  }) {
    final parts = jwt.split('.');
    if (parts.length < 2) return false;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final map = jsonDecode(utf8.decode(base64Url.decode(normalized)));
      if (map is Map<String, dynamic> && map['exp'] is num) {
        final expMs = (map['exp'] as num).toInt() * 1000;
        final cutoff = (now ?? DateTime.now().toUtc()).add(skew);
        return cutoff.millisecondsSinceEpoch >= expMs;
      }
    } catch (_) {}
    return false;
  }

  Future<String?> resolveFreshAccessToken({String? fallbackToken}) async {
    final store = _tokenStore;
    if (store == null) return fallbackToken;
    var access = await store.readAccess();
    if (access != null &&
        access.isNotEmpty &&
        !isJwtExpiredOrExpiring(access)) {
      return access;
    }
    final refresh = await store.readRefresh();
    if (refresh == null || refresh.isEmpty) {
      return access ?? fallbackToken;
    }
    try {
      final dio =
          _refreshClient ??
          Dio(
            BaseOptions(
              baseUrl: AppConfig.apiBaseUrl,
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 8),
            ),
          );
      final response = await dio.post<Map<String, dynamic>>(
        '/api/auth/refresh',
        data: {'refreshToken': refresh},
      );
      final data = response.data;
      final newAccess = data?['accessToken'] as String?;
      final newRefresh = data?['refreshToken'] as String?;
      if (newAccess != null && newRefresh != null) {
        await store.write(access: newAccess, refresh: newRefresh);
        return newAccess;
      }
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 400 || status == 401 || status == 403) {
        await store.clear();
        return null;
      }
    } catch (_) {}
    return access ?? fallbackToken;
  }

  StompClient connect({required String accessToken}) {
    final stompHeaders = <String, String>{
      'Authorization': 'Bearer $accessToken',
    };
    final wsHeaders = <String, dynamic>{'Authorization': 'Bearer $accessToken'};
    return StompClient(
      config: StompConfig(
        url: wsEndpoint(),
        stompConnectHeaders: stompHeaders,
        webSocketConnectHeaders: wsHeaders,
        reconnectDelay: const Duration(seconds: 5),
        beforeConnect: () async {
          final fresh = await resolveFreshAccessToken(
            fallbackToken: accessToken,
          );
          if (fresh != null && fresh.isNotEmpty) {
            stompHeaders['Authorization'] = 'Bearer $fresh';
            wsHeaders['Authorization'] = 'Bearer $fresh';
          }
        },
        onConnect: (_) {},
        onWebSocketError: (_) {},
      ),
    );
  }

  StompClient subscribeIncident({
    required String accessToken,
    required String incidentId,
    required void Function() onUpdate,
  }) {
    final stompHeaders = <String, String>{
      'Authorization': 'Bearer $accessToken',
    };
    final wsHeaders = <String, dynamic>{'Authorization': 'Bearer $accessToken'};
    late final StompClient client;
    client = StompClient(
      config: StompConfig(
        url: wsEndpoint(),
        stompConnectHeaders: stompHeaders,
        webSocketConnectHeaders: wsHeaders,
        reconnectDelay: const Duration(seconds: 5),
        beforeConnect: () async {
          final fresh = await resolveFreshAccessToken(
            fallbackToken: accessToken,
          );
          if (fresh != null && fresh.isNotEmpty) {
            stompHeaders['Authorization'] = 'Bearer $fresh';
            wsHeaders['Authorization'] = 'Bearer $fresh';
          }
        },
        onConnect: (_) {
          client.subscribe(
            destination: '/topic/incidents/$incidentId',
            callback: (_) => onUpdate(),
          );
          onUpdate();
        },
        onWebSocketError: (_) {},
      ),
    );
    return client;
  }

  StompClient subscribeUserAndDisaster({
    required String accessToken,
    required String userId,
    required void Function(Map<String, dynamic> payload) onUserNotification,
    required void Function(Map<String, dynamic> payload) onDisasterBroadcast,
    void Function(Map<String, dynamic> payload)? onEccIncidentFeed,
    void Function()? onResyncRequired,
    bool subscribeEccFeed = false,
  }) {
    final stompHeaders = <String, String>{
      'Authorization': 'Bearer $accessToken',
    };
    final wsHeaders = <String, dynamic>{'Authorization': 'Bearer $accessToken'};
    late final StompClient client;
    client = StompClient(
      config: StompConfig(
        url: wsEndpoint(),
        stompConnectHeaders: stompHeaders,
        webSocketConnectHeaders: wsHeaders,
        reconnectDelay: const Duration(seconds: 5),
        beforeConnect: () async {
          final fresh = await resolveFreshAccessToken(
            fallbackToken: accessToken,
          );
          if (fresh != null && fresh.isNotEmpty) {
            stompHeaders['Authorization'] = 'Bearer $fresh';
            wsHeaders['Authorization'] = 'Bearer $fresh';
          }
        },
        onConnect: (_) {
          client.subscribe(
            destination: '/topic/users/$userId/notifications',
            callback: (frame) {
              final map = _decodeFrameJson(frame.body);
              if (map != null) onUserNotification(map);
            },
          );
          client.subscribe(
            destination: '/topic/disaster',
            callback: (frame) {
              final map = _decodeFrameJson(frame.body);
              if (map != null) onDisasterBroadcast(map);
            },
          );
          if (subscribeEccFeed && onEccIncidentFeed != null) {
            client.subscribe(
              destination: '/topic/ecc/incidents',
              callback: (frame) {
                final map = _decodeFrameJson(frame.body);
                if (map != null) onEccIncidentFeed(map);
              },
            );
          }
          onResyncRequired?.call();
        },
        onWebSocketError: (_) {},
      ),
    );
    return client;
  }

  static Map<String, dynamic>? _decodeFrameJson(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }
}
