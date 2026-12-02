import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Status koneksi WebSocket ke server relay mabar.nufat.id.
enum NufatWsState {
  disconnected,
  connecting,
  connected,
  error,
}

/// Konektor WebSocket reusable untuk seluruh game di Nufat Games (Flutter).
///
/// Terhubung ke Cloudflare Workers Durable Objects generic Pub/Sub channel:
/// `wss://mabar.nufat.id/ch/nufatgames/<game>-<room>?name=<player>`
///
/// Mendukung:
/// - Broadcast JSON event antar-pemain (`sendEvent` / `sendJson`)
/// - Tracking jumlah pemain online (`onlineCount`)
/// - Heartbeat ping/pong otomatis tiap 25 detik agar koneksi tetap aktif
/// - Cek jumlah online via HTTP GET (`fetchOnlineCount`)
class NufatWsService {
  static const String defaultHost = 'mabar.nufat.id';
  static const String defaultApp = 'nufatgames';

  final String host;
  final String appName;

  NufatWsService({
    this.host = defaultHost,
    this.appName = defaultApp,
  });

  final StreamController<Map<String, dynamic>> _messagesCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<NufatWsState> _statesCtrl =
      StreamController<NufatWsState>.broadcast();

  final ValueNotifier<int> onlineCount = ValueNotifier<int>(0);

  WebSocket? _socket;
  StreamSubscription<dynamic>? _sub;
  Timer? _heartbeat;
  NufatWsState _state = NufatWsState.disconnected;
  String? _currentChannel;
  String? _lastError;
  bool _disposed = false;

  /// Stream pesan JSON masuk dari pemain lain atau server.
  Stream<Map<String, dynamic>> get messages => _messagesCtrl.stream;

  /// Stream perubahan status koneksi.
  Stream<NufatWsState> get states => _statesCtrl.stream;

  NufatWsState get state => _state;
  bool get isConnected =>
      _state == NufatWsState.connected &&
      _socket != null &&
      _socket!.readyState == WebSocket.open;
  String? get currentChannel => _currentChannel;
  String? get lastError => _lastError;

  /// Membuat nama channel aman sesuai regex Worker (`[a-z0-9_-]{1,64}`).
  static String channelFor(String gameId, String roomCode) {
    final g = _sanitize(gameId, fallback: 'game', maxLen: 24);
    final r = _sanitize(roomCode, fallback: 'room', maxLen: 36);
    final combined = '$g-$r';
    return combined.length > 64 ? combined.substring(0, 64) : combined;
  }

  /// Membuat kode room acak yang mudah dibagikan (tanpa karakter ambigu 0/O/1/I).
  static String generateRoomCode([int length = 6]) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rng = Random.secure();
    return List.generate(length, (_) => chars[rng.nextInt(chars.length)])
        .join();
  }

  static String _sanitize(
    String raw, {
    required String fallback,
    required int maxLen,
  }) {
    final cleaned = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]+'), '');
    if (cleaned.isEmpty) return fallback;
    return cleaned.length > maxLen ? cleaned.substring(0, maxLen) : cleaned;
  }

  void _setState(NufatWsState next, {String? error}) {
    _state = next;
    _lastError = error;
    if (!_disposed && !_statesCtrl.isClosed) {
      _statesCtrl.add(next);
    }
  }

  /// Membuka koneksi WebSocket ke channel `<gameId>-<roomCode>`.
  Future<void> connect({
    required String gameId,
    required String roomCode,
    String playerName = 'Player',
    String? apiKey,
  }) async {
    await disconnect();
    if (_disposed) return;

    final channel = channelFor(gameId, roomCode);
    final safeName = playerName.trim().isEmpty
        ? 'Player'
        : playerName.trim().substring(0, min(24, playerName.trim().length));

    final query = <String, String>{'name': safeName};
    final trimmedKey = apiKey?.trim() ?? '';
    if (trimmedKey.isNotEmpty) {
      query['key'] = trimmedKey;
    }

    final uri = Uri(
      scheme: 'wss',
      host: host,
      path: '/ch/$appName/$channel',
      queryParameters: query,
    );

    _currentChannel = channel;
    _setState(NufatWsState.connecting);

    try {
      final ws = await WebSocket.connect(uri.toString())
          .timeout(const Duration(seconds: 10));
      if (_disposed) {
        await ws.close();
        return;
      }

      _socket = ws;
      _setState(NufatWsState.connected);

      _sub = ws.listen(
        _handleRawFrame,
        onError: (Object err) {
          _stopHeartbeat();
          _setState(NufatWsState.error, error: err.toString());
        },
        onDone: () {
          _stopHeartbeat();
          _socket = null;
          onlineCount.value = 0;
          if (_state != NufatWsState.error) {
            _setState(NufatWsState.disconnected);
          }
        },
        cancelOnError: false,
      );

      _startHeartbeat();
    } catch (e) {
      _stopHeartbeat();
      _socket = null;
      _setState(NufatWsState.error, error: e.toString());
      rethrow;
    }
  }

  void _handleRawFrame(dynamic raw) {
    if (_disposed || raw is! String) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;

      final type = decoded['t']?.toString();
      if (type == 'pong') return;

      if (type == 'connected' || type == 'presence') {
        final online = decoded['online'];
        if (online is int) {
          onlineCount.value = online;
        }
      }

      if (!_messagesCtrl.isClosed) {
        _messagesCtrl.add(decoded);
      }
    } catch (_) {
      // Abaikan frame non-JSON
    }
  }

  void _startHeartbeat() {
    _stopHeartbeat();
    _heartbeat = Timer.periodic(const Duration(seconds: 25), (_) {
      if (isConnected) {
        sendJson(const {'t': 'ping'});
      }
    });
  }

  void _stopHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = null;
  }

  /// Mengirim payload JSON mentah ke seluruh pemain lain di channel yang sama.
  void sendJson(Map<String, dynamic> payload) {
    final ws = _socket;
    if (ws == null || ws.readyState != WebSocket.open) return;
    try {
      ws.add(jsonEncode(payload));
    } catch (e) {
      _setState(NufatWsState.error, error: e.toString());
    }
  }

  /// Helper kirim event bertipe standar: `{"t": type, ...data}`.
  void sendEvent(String type, [Map<String, dynamic> data = const {}]) {
    sendJson(<String, dynamic>{'t': type, ...data});
  }

  /// Mengecek jumlah pemain online pada suatu room tanpa membuka WebSocket.
  Future<int?> fetchOnlineCount({
    required String gameId,
    required String roomCode,
    String? apiKey,
  }) async {
    final channel = channelFor(gameId, roomCode);
    final query = <String, String>{};
    final trimmedKey = apiKey?.trim() ?? '';
    if (trimmedKey.isNotEmpty) {
      query['key'] = trimmedKey;
    }

    final uri = Uri.https(
      host,
      '/ch/$appName/$channel',
      query.isEmpty ? null : query,
    );

    try {
      final resp = await http.get(uri).timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return null;
      final body = jsonDecode(resp.body);
      if (body is Map<String, dynamic> && body['online'] is int) {
        return body['online'] as int;
      }
    } catch (_) {
      // Kembalikan null jika offline / timeout
    }
    return null;
  }

  /// Memutus koneksi WebSocket dengan bersih.
  Future<void> disconnect() async {
    _stopHeartbeat();
    final sub = _sub;
    _sub = null;
    await sub?.cancel();

    final ws = _socket;
    _socket = null;
    if (ws != null) {
      try {
        await ws.close();
      } catch (_) {}
    }

    _currentChannel = null;
    onlineCount.value = 0;
    if (!_disposed && _state != NufatWsState.disconnected) {
      _setState(NufatWsState.disconnected);
    }
  }

  /// Menutup seluruh stream dan resource saat layar ditutup.
  void dispose() {
    _disposed = true;
    _stopHeartbeat();
    _sub?.cancel();
    _socket?.close();
    _socket = null;
    onlineCount.dispose();
    _messagesCtrl.close();
    _statesCtrl.close();
  }
}
