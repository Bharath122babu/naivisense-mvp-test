import 'offline_sync_queue.dart';
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/socket_provider.dart';
import 'account_cache.dart';
import 'api_service.dart';
import 'storage_service.dart';
import 'socket_service.dart';
import 'resource_cache.dart';

class SocketEventHandler {
  final Ref ref;
  SocketEventHandler(this.ref);
  bool _initialized = false;
  Timer? _refreshTimer;
  bool _renewing = false;
  DateTime? _lastRenewal;
  SocketService? _service;

  Future<void> _renewCredentials() async {
    final now = DateTime.now();
    if (!_initialized ||
        _renewing ||
        (_lastRenewal != null &&
            now.difference(_lastRenewal!) < const Duration(seconds: 30)))
      return;
    _renewing = true;
    _lastRenewal = now;
    try {
      final user = await StorageService.instance.getUserId();
      await ref.read(apiServiceProvider).get('/auth/me');
      if (!_initialized || user != await StorageService.instance.getUserId())
        return;
      final token = await StorageService.instance.getAccessToken();
      if (_initialized && token != null)
        ref.read(socketServiceProvider).refreshCredentials(token);
    } catch (_) {
      // The HTTP auth interceptor owns expired-session handling.
    } finally {
      _renewing = false;
    }
  }

  void initialize() {
    if (_initialized) return;
    _initialized = true;
    final socket = ref.read(socketServiceProvider);
    _service = socket;
    socket.on('dataChanged', (dynamic data) {
      if (data is Map && data['resource'] is String) {
        final resource = data['resource'] as String;
        if (resource == 'access') {
          invalidateAccountReads(ref);
          unawaited(_renewCredentials());
        } else {
          ref
              .read(resourceCacheProvider)
              .changed(
                resource,
                childId: data['childId'] as String?,
                centerId: data['centerId'] as String?,
                revision: data['revision'] is int
                    ? data['revision'] as int
                    : null,
              );
        }
        return;
      }
      // Compatibility with older backends sending an empty invalidation.
      _refreshTimer ??= Timer(const Duration(seconds: 2), () {
        _refreshTimer = null;
        if (_initialized) invalidateAccountReads(ref);
      });
    });
    socket.on('sessionUpdated', (dynamic data) {
      ref
          .read(resourceCacheProvider)
          .changed(
            'sessions',
            childId: data is Map ? data['childId'] as String? : null,
          );
    });
    socket.on('authenticationRequired', (_) => unawaited(_renewCredentials()));
    // Reconnects may have missed any number of events while offline.
    socket.on('connectionRestored', (_) {
      ref.read(resourceCacheProvider).reconnect();
      unawaited(_renewCredentials());
      unawaited(OfflineSyncQueue.instance.replayPending(ref.read(apiServiceProvider)));
    });
  }

  void dispose() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    _lastRenewal = null;
    _service?.removeAllListeners();
    _service = null;
    _initialized = false;
  }
}
