import 'dart:async';
import 'package:flutter/foundation.dart';

import 'package:socket_io_client/socket_io_client.dart' as IO;

class SocketService {
  SocketService._() : _socketFactory = IO.io;

  SocketService.forTesting({
    required IO.Socket Function(String, Map<String, dynamic>) socketFactory,
  }) : _socketFactory = socketFactory;

  final IO.Socket Function(String, Map<String, dynamic>) _socketFactory;
  final Map<String, Function(dynamic)> _listeners = {};

  static final SocketService instance = SocketService._();

  IO.Socket? _socket;
  String? _connectedUserId;
  String? _connectedToken;
  int _generation = 0;

  bool get isConnected => _socket?.connected ?? false;

  IO.Socket get socket {
    final current = _socket;
    if (current == null) {
      throw Exception('Socket has not been initialized.');
    }
    return current;
  }

  /// Connect to Socket.IO for exactly one authenticated session.
  ///
  /// Every reconnect attempt is generation-scoped. This prevents callbacks
  /// from an old account/socket from mutating or emitting through a newer
  /// account's connection during fast logout/login or token refresh flows.
  Future<void> connect({
    required String baseUrl,
    required String token,
    required String userId,
  }) async {
    if (_socket != null &&
        _socket!.connected &&
        _connectedUserId == userId &&
        _connectedToken == token) {
      return;
    }

    disconnect();
    final generation = _generation;
    final completer = Completer<void>();

    final candidate = _socketFactory(
      baseUrl,
      IO.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableForceNew()
          .disableMultiplex()
          .enableReconnection()
          .setReconnectionAttempts(double.infinity)
          .setReconnectionDelay(1000)
          .setReconnectionDelayMax(30000)
          .setTimeout(10000)
          .setAuth(kIsWeb ? {} : {'token': token})
          .build(),
    );
    _socket = candidate;

    bool isCurrent() =>
        generation == _generation && identical(_socket, candidate);

    candidate.onConnect((_) {
      if (!isCurrent()) {
        candidate.disconnect();
        candidate.dispose();
        if (!completer.isCompleted) {
          completer.completeError(
            StateError('Socket connection was superseded by a newer session.'),
          );
        }
        return;
      }

      _connectedUserId = userId;
      _connectedToken = kIsWeb
          ? 'cookie-session'
          : candidate.auth['token'] as String;
      candidate.emit('joinRoom', userId);
      _listeners['connectionRestored']?.call(null);

      if (!completer.isCompleted) {
        completer.complete();
      }
    });

    candidate.onDisconnect((reason) {
      if (!isCurrent()) return;
      _connectedUserId = null;
      _connectedToken = null;
      if (reason == 'io server disconnect')
        _listeners['authenticationRequired']?.call(null);
    });

    candidate.onReconnect((_) {
      if (!isCurrent()) return;
      candidate.emit('joinRoom', userId);
    });

    candidate.onConnectError((err) {
      if (!isCurrent()) {
        if (!completer.isCompleted) {
          completer.completeError(
            StateError('Socket connection was superseded by a newer session.'),
          );
        }
        return;
      }

      _connectedUserId = null;
      _connectedToken = null;
      _listeners['authenticationRequired']?.call(null);
      if (!completer.isCompleted) {
        completer.completeError(err);
      }
    });

    // Keep handlers installed for reconnects, but deliberately do not log
    // token-bearing socket diagnostics in production-facing builds.
    candidate.onReconnectAttempt((_) {});
    candidate.onError((_) {});

    for (final entry in _listeners.entries) {
      if (!{'connectionRestored', 'authenticationRequired'}.contains(entry.key))
        _bind(entry.key, entry.value);
    }
    candidate.connect();
    return completer.future;
  }

  /// Disconnect and invalidate all callbacks belonging to the old socket.
  void refreshCredentials(String token) {
    final current = _socket;
    if (current == null) return;
    current.auth = kIsWeb ? {} : {'token': token};
    // Keep event listeners while renewing the authenticated connection.
    current.disconnect();
    current.connect();
  }

  /// Disconnect and invalidate all callbacks belonging to the old socket.
  void disconnectIfSession({required String token, required String userId}) {
    if (_connectedUserId == userId && _connectedToken == token) {
      disconnect();
    }
  }

  /// Disconnect and invalidate all callbacks belonging to the old socket.
  void disconnect() {
    _generation += 1;
    _connectedUserId = null;
    _connectedToken = null;

    final old = _socket;
    _socket = null;
    if (old == null) return;

    old.clearListeners();
    old.disconnect();
    old.dispose();
  }

  void emit(String event, dynamic data) {
    final current = _socket;
    if (current == null || !current.connected) return;
    current.emit(event, data);
  }

  void _bind(String event, Function(dynamic) callback) {
    final current = _socket;
    if (current == null) return;
    final generation = _generation;
    current.off(event);
    current.on(event, (data) {
      if (generation == _generation && identical(current, _socket)) {
        callback(data);
      }
    });
  }

  void on(String event, Function(dynamic) callback) {
    _listeners[event] = callback;
    if (!{'connectionRestored', 'authenticationRequired'}.contains(event))
      _bind(event, callback);
  }

  void off(String event) {
    _listeners.remove(event);
    if (!{'connectionRestored', 'authenticationRequired'}.contains(event))
      _socket?.off(event);
  }

  void removeAllListeners() {
    for (final event in _listeners.keys.toList()) {
      off(event);
    }
  }
}
