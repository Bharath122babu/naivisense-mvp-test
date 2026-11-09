import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/repositories/google_calendar_repository.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/features/center_head/widgets/google_calendar_card.dart';

class FakeCalendar extends GoogleCalendarRepository {
  FakeCalendar() : super(ApiService());
  bool configured = false;
  bool connected = false;
  bool fail = false;
  int syncCalls = 0;
  int disconnectCalls = 0;
  @override
  Future<Map<String, dynamic>> status() async {
    if (fail) throw const AppException('Connection lost');
    return {
      'configured': configured,
      'connected': connected,
      'email': connected ? 'calendar@example.test' : null,
    };
  }

  @override
  Future<int> syncUpcoming() async {
    syncCalls++;
    return 2;
  }

  @override
  Future<bool> disconnect() async {
    disconnectCalls++;
    connected = false;
    return true;
  }
}

Future<void> showCalendar(WidgetTester tester, FakeCalendar repository) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        googleCalendarRepositoryProvider.overrideWithValue(repository),
      ],
      child: const MaterialApp(home: GoogleCalendarScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'unconfigured Calendar explains setup and prevents empty OAuth launch',
    (tester) async {
      await showCalendar(tester, FakeCalendar());
      expect(
        find.text('Calendar setup is required on the server.'),
        findsOneWidget,
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
    },
  );
  testWidgets('connection failure can be retried', (tester) async {
    final repo = FakeCalendar()..fail = true;
    await showCalendar(tester, repo);
    expect(find.text('Connection lost'), findsOneWidget);
    repo.fail = false;
    repo.configured = true;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Calendar is not connected yet.'), findsOneWidget);
  });
  testWidgets(
    'connected account sync and disconnect require explicit actions',
    (tester) async {
      final repo = FakeCalendar()
        ..configured = true
        ..connected = true;
      await showCalendar(tester, repo);
      expect(find.textContaining('calendar@example.test'), findsOneWidget);
      expect(repo.syncCalls, 0);
      await tester.ensureVisible(find.text('Sync upcoming appointments'));
      await tester.tap(find.text('Sync upcoming appointments'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sync'));
      await tester.pumpAndSettle();
      expect(repo.syncCalls, 1);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Disconnect'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Disconnect'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Disconnect').last);
      await tester.pumpAndSettle();
      expect(repo.disconnectCalls, 1);
      expect(find.text('Calendar is not connected yet.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
