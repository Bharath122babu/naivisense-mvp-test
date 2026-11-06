import 'dart:async';
import 'dart:math';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'error_handler_service.dart';

final resourceCacheProvider = Provider<ResourceCache>((ref) {
  final cache = ResourceCache();
  WidgetsBinding.instance.addObserver(cache);
  ref.onDispose(() {
    WidgetsBinding.instance.removeObserver(cache);
    cache.dispose();
  });
  return cache;
});

/// Tracks read providers, never editors/uploads or persistent clinical data.
/// Socket versions are hints to re-read through the authorized API.
class ResourceCache with WidgetsBindingObserver {
  final Set<ResourceRead> _reads = {};
  final Map<String, int> _versions = {};
  final DateTime Function() clock;
  final double Function() jitter;
  bool _foreground = true;

  ResourceCache({DateTime Function()? clock, double Function()? jitter})
    : clock = clock ?? DateTime.now,
      jitter = jitter ?? Random().nextDouble;

  ResourceRead register({
    required String resource,
    String? childId,
    required Duration maxAge,
    required void Function() invalidate,
  }) {
    final read = ResourceRead._(this, resource, childId, maxAge, invalidate);
    _reads.add(read);
    return read;
  }

  void changed(
    String resource, {
    String? childId,
    String? centerId,
    int? revision,
  }) {
    if (revision != null && centerId != null) {
      final key = '$centerId/$childId/$resource';
      if ((_versions[key] ?? -1) >= revision) return;
      // Bound hints retained during a long account session.
      if (_versions.length >= 2048 && !_versions.containsKey(key)) {
        _versions.clear();
      }
      _versions[key] = revision;
    }
    for (final read in _reads.toList()) {
      if (read.resource == resource &&
          (childId == null ||
              read.childId == null ||
              read.childId == childId)) {
        read.stale();
      }
    }
  }

  void reconnect() {
    for (final read in _reads.toList()) {
      read.stale();
    }
  }

  /// Account invalidation elsewhere removes providers; forget old hints too.
  void reset() => _versions.clear();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    for (final read in _reads.toList()) {
      if (_foreground) {
        read.schedule();
      } else {
        read._timer?.cancel();
      }
    }
  }

  void dispose() {
    for (final read in _reads.toList()) {
      read.dispose();
    }
    _versions.clear();
  }
}

class ResourceRead {
  final ResourceCache cache;
  final String resource;
  final String? childId;
  final Duration maxAge;
  final void Function() invalidate;
  Timer? _timer;
  DateTime? _freshUntil;
  DateTime? _retryNotBefore;
  bool _active = true;
  bool _disposed = false;
  bool _loading = true;
  bool _invalidating = false;
  bool _changedDuringLoad = false;

  ResourceRead._(
    this.cache,
    this.resource,
    this.childId,
    this.maxAge,
    this.invalidate,
  );

  void loaded(DateTime started) {
    if (_disposed) return;
    _loading = false;
    _retryNotBefore = null;
    // Age starts before the request, never after an arbitrarily slow response.
    _freshUntil = _changedDuringLoad ? started : started.add(maxAge);
    schedule();
  }

  void failed({bool retryable = true, Duration? retryAfter}) {
    if (_disposed) return;
    _loading = false;
    // Back off failed reads instead of hot-looping on an expired deadline.
    _freshUntil = retryable
        ? cache.clock().add(
            retryAfter != null && retryAfter > maxAge ? retryAfter : maxAge,
          )
        : null;
    _retryNotBefore = _freshUntil;
    schedule();
  }

  void pause() {
    _active = false;
    _timer?.cancel();
  }

  void resume() {
    _active = true;
    schedule();
  }

  void stale() {
    if (_disposed) return;
    _changedDuringLoad = true;
    _freshUntil = cache.clock();
    schedule();
  }

  void schedule() {
    _timer?.cancel();
    if (_disposed ||
        !_active ||
        !cache._foreground ||
        _loading ||
        _invalidating ||
        _freshUntil == null) {
      return;
    }
    final deadline =
        _retryNotBefore != null && _retryNotBefore!.isAfter(_freshUntil!)
        ? _retryNotBefore!
        : _freshUntil!;
    final remaining = deadline.difference(cache.clock());
    // Expired/event reads get a small jitter to coalesce bursts and avoid every
    // device hitting the API together. Idle providers never poll.
    final delay = remaining > Duration.zero
        ? remaining
        : Duration(milliseconds: 100 + (cache.jitter() * 400).toInt());
    _timer = Timer(delay, () {
      if (_disposed || !_active || !cache._foreground) return;
      _invalidating = true;
      invalidate();
    });
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    cache._reads.remove(this);
  }
}

Duration resourceMaxAge(String resource) => switch (resource) {
  'sessions' || 'alerts' || 'notifications' => const Duration(seconds: 30),
  'progress' || 'assessments' => const Duration(seconds: 120),
  'accounts' => const Duration(minutes: 5),
  _ => const Duration(seconds: 60),
};

Future<T> resourceRead<T>(
  Ref ref, {
  required String resource,
  String? childId,
  required Future<T> Function() load,
}) async {
  final cache = ref.read(resourceCacheProvider);
  final started = cache.clock();
  final read = cache.register(
    resource: resource,
    childId: childId,
    maxAge: resourceMaxAge(resource),
    invalidate: ref.invalidateSelf,
  );
  ref.onCancel(read.pause);
  ref.onResume(read.resume);
  ref.onDispose(read.dispose);
  try {
    final value = await load();
    read.loaded(started);
    return value;
  } catch (error) {
    final failure = ErrorHandlerService.handle(error);
    read.failed(retryable: failure.retryable, retryAfter: failure.retryAfter);
    throw failure;
  }
}
