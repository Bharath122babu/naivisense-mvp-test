import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';

/// Optional wake-up for the free, persistent demonstration server.
/// Credentials and clinical requests always go directly to the API server.
class CloudDemoService with WidgetsBindingObserver {
  CloudDemoService._();
  static final instance = CloudDemoService._();
  static const wakeUrl = String.fromEnvironment('NAIVISENSE_WAKE_URL');
  static bool get enabled => wakeUrl.isNotEmpty;

  final _client = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 55),
    ),
  );
  Future<void>? _pending;
  DateTime? _readyUntil;
  Timer? _timer;

  void start() {
    if (!enabled) return;
    WidgetsBinding.instance.addObserver(this);
    _resume();
  }

  void _resume() {
    _timer?.cancel();
    unawaited(ensureReady());
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(ensureReady());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _readyUntil = null;
      _resume();
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  Future<void> ensureReady({bool force = false}) async {
    if (!enabled) return;
    if (!force && _readyUntil?.isAfter(DateTime.now()) == true) return;
    if (_pending != null) return _pending;
    _pending = _wake();
    try {
      await _pending;
    } finally {
      _pending = null;
    }
  }

  Future<void> _wake() async {
    try {
      final response = await _client.get<dynamic>(wakeUrl);
      if (response.data is Map && response.data['ready'] == true) {
        _readyUntil = DateTime.now().add(const Duration(seconds: 15));
      }
    } catch (_) {
      // The direct API may still be healthy if only the wake service is down.
      // Its normal network error handling remains responsible for the UI.
      _readyUntil = null;
    }
  }
}
