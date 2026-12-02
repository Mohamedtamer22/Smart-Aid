import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stomp_dart_client/stomp_dart_client.dart';
import '../config/app_config.dart';

final incidentSocketProvider = Provider<IncidentSocket>(
  (_) => IncidentSocket(),
);

/// Authenticated STOMP transport for confirmed incident updates.
/// REST remains authoritative after reconnecting or a missed message.
class IncidentSocket {
  StompClient connect({required String accessToken}) {
    final endpoint = Uri.parse(AppConfig.apiBaseUrl)
        .replace(
          scheme: AppConfig.apiBaseUrl.startsWith('https') ? 'wss' : 'ws',
          path: '/ws',
        )
        .toString();
    return StompClient(
      config: StompConfig(
        url: endpoint,
        stompConnectHeaders: {'Authorization': 'Bearer $accessToken'},
        webSocketConnectHeaders: {'Authorization': 'Bearer $accessToken'},
        reconnectDelay: const Duration(seconds: 5),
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
    final endpoint = Uri.parse(AppConfig.apiBaseUrl)
        .replace(
          scheme: AppConfig.apiBaseUrl.startsWith('https') ? 'wss' : 'ws',
          path: '/ws',
        )
        .toString();
    late final StompClient client;
    client = StompClient(
      config: StompConfig(
        url: endpoint,
        stompConnectHeaders: {'Authorization': 'Bearer $accessToken'},
        webSocketConnectHeaders: {'Authorization': 'Bearer $accessToken'},
        reconnectDelay: const Duration(seconds: 5),
        onConnect: (_) {
          client.subscribe(
            destination: '/topic/incidents/$incidentId',
            callback: (_) => onUpdate(),
          );
        },
        onWebSocketError: (_) {},
      ),
    );
    return client;
  }
}
