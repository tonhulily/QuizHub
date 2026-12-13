import 'dart:async';

import 'package:stomp_dart_client/stomp_dart_client.dart';
import '../config/app_config.dart';
import '../network/api_client.dart';
import '../network/api_endpoints.dart';
import '../storage/token_storage.dart';

class NotificationRealtime {
  static const destination = '/user/queue/notifications';

  final ApiClient _api;
  final TokenStorage _tokens;
  final String url;
  final Duration retry;
  final void Function() onChanged;

  NotificationRealtime(
    this._api,
    this._tokens, {
    required this.onChanged,
    this.url = AppConfig.wsUrl,
    this.retry = const Duration(seconds: 5),
  });

  StompClient? _client;
  Timer? _retryTimer;
  int _generation = 0;
  bool _stopped = false;
  int _attempt = 0;

  Future<void> connect() async {
    if (_stopped) return;
    _drop();
    final generation = _generation;
    try {
      await _api.getVoid(ApiEndpoints.me);
      final token = _tokens.accessToken;
      if (generation != _generation || token == null || token.isEmpty) return;

      _client = StompClient(
        config: StompConfig(
          url: url,
          reconnectDelay: Duration.zero,
          connectionTimeout: const Duration(seconds: 12),
          heartbeatIncoming: const Duration(seconds: 10),
          heartbeatOutgoing: const Duration(seconds: 10),
          stompConnectHeaders: {'Authorization': 'Bearer $token'},
          onConnect: (_) {
            if (generation != _generation) return;
            _attempt = 0;
            _client?.subscribe(
              destination: destination,
              callback: (_) {
                if (generation == _generation) onChanged();
              },
            );
            onChanged();
          },
          onStompError: (_) => _lost(generation),
          onWebSocketError: (_) => _lost(generation),
          onWebSocketDone: () => _lost(generation),
        ),
      )..activate();
    } catch (_) {
      _lost(generation);
    }
  }

  void stop() {
    _stopped = true;
    _drop();
  }

  void _lost(int generation) {
    if (generation != _generation || _stopped) return;
    _drop();
    // Giãn dần 5, 10, 20, 40, 80 giây để đỡ tốn pin khi mất mạng lâu.
    _retryTimer = Timer(retry * (1 << _attempt.clamp(0, 4)), connect);
    _attempt++;
  }

  void _drop() {
    _generation++;
    _retryTimer?.cancel();
    final client = _client;
    _client = null;
    try {
      client?.deactivate();
    } on StompBadStateException {
      // Socket đã đóng trước khi kịp gửi DISCONNECT.
    }
  }
}
