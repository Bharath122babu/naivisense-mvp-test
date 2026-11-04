import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/services/resource_cache.dart';

void main() {
  testWidgets(
    'terminal failures do not poll; transient reads honor the server delay',
    (tester) async {
      final now = DateTime.utc(2026);
      final cache = ResourceCache(clock: () => now, jitter: () => 0);
      addTearDown(cache.dispose);
      var terminal = 0, transient = 0;
      cache
          .register(
            resource: 'accounts',
            maxAge: const Duration(seconds: 30),
            invalidate: () => terminal++,
          )
          .failed(retryable: false);
      final delayed = cache.register(
        resource: 'sessions',
        maxAge: const Duration(seconds: 30),
        invalidate: () => transient++,
      );
      delayed.failed(retryAfter: const Duration(minutes: 2));
      delayed.stale(); // A socket/reconnect hint must not bypass Retry-After.
      await tester.pump(const Duration(seconds: 119));
      expect((terminal, transient), (0, 0));
      await tester.pump(const Duration(seconds: 2));
      expect((terminal, transient), (0, 1));
    },
  );
  testWidgets(
    'only the affected child/resource refreshes; old events are ignored',
    (tester) async {
      final now = DateTime.utc(2026);
      final cache = ResourceCache(clock: () => now, jitter: () => 0);
      addTearDown(cache.dispose);
      var sessions = 0, otherChild = 0, plans = 0;
      for (final (resource, child, action) in [
        ('sessions', 'one', () => sessions++),
        ('sessions', 'two', () => otherChild++),
        ('home_plan', 'one', () => plans++),
      ]) {
        cache
            .register(
              resource: resource,
              childId: child,
              maxAge: const Duration(minutes: 1),
              invalidate: action,
            )
            .loaded(now);
      }
      cache.changed(
        'sessions',
        childId: 'one',
        centerId: 'centre',
        revision: 2,
      );
      cache.changed(
        'sessions',
        childId: 'one',
        centerId: 'centre',
        revision: 2,
      );
      cache.changed(
        'sessions',
        childId: 'one',
        centerId: 'centre',
        revision: 1,
      );
      await tester.pump(const Duration(milliseconds: 110));
      expect((sessions, otherChild, plans), (1, 0, 0));
      cache.dispose();
    },
  );

  testWidgets(
    'idle and background reads do not poll; expiry recovers on foreground',
    (tester) async {
      var now = DateTime.utc(2026);
      final cache = ResourceCache(clock: () => now, jitter: () => 0);
      addTearDown(cache.dispose);
      var calls = 0;
      final read = cache.register(
        resource: 'sessions',
        maxAge: const Duration(seconds: 30),
        invalidate: () => calls++,
      );
      read.loaded(now);
      read.pause();
      now = now.add(const Duration(minutes: 2));
      await tester.pump(const Duration(minutes: 2));
      expect(calls, 0);
      cache.didChangeAppLifecycleState(AppLifecycleState.paused);
      read.resume();
      await tester.pump(const Duration(seconds: 1));
      expect(calls, 0);
      cache.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 110));
      expect(calls, 1);
      cache.dispose();
    },
  );

  testWidgets(
    'change during a slow read forces validation without a fill loop',
    (tester) async {
      var now = DateTime.utc(2026);
      final cache = ResourceCache(clock: () => now, jitter: () => 0);
      addTearDown(cache.dispose);
      var calls = 0;
      final started = now;
      final read = cache.register(
        resource: 'home_plan',
        childId: 'one',
        maxAge: const Duration(minutes: 1),
        invalidate: () => calls++,
      );
      cache.changed('home_plan', childId: 'one');
      now = now.add(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      expect(calls, 0);
      read.loaded(started);
      await tester.pump(const Duration(milliseconds: 110));
      expect(calls, 1);
      await tester.pump(const Duration(minutes: 3));
      expect(calls, 1);
      cache.dispose();
    },
  );

  testWidgets('failed reads back off and disposed accounts never refresh', (
    tester,
  ) async {
    var now = DateTime.utc(2026);
    final cache = ResourceCache(clock: () => now, jitter: () => 0);
    var calls = 0;
    final read = cache.register(
      resource: 'sessions',
      maxAge: const Duration(seconds: 30),
      invalidate: () => calls++,
    );
    now = now.add(const Duration(minutes: 1));
    read.failed();
    await tester.pump(const Duration(seconds: 1));
    expect(calls, 0);
    cache.dispose();
    await tester.pump(const Duration(minutes: 1));
    expect(calls, 0);
  });
}
