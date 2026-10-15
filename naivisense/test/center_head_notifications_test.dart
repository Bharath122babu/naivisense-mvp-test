// Coverage for the new Centre Head Notifications module:
// - `NotificationsScreen` — inbox (`GET /notifications`, mark read via
//   `PATCH /notifications/:id/read`), entry point (AppBar action
//   desktop/tablet, FAB mobile — same split `PaymentsScreen` already
//   established).
// - `ComposeNotificationForm` — first UI entry point for
//   `POST /notifications` (center_head-only, already-existing backend).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/notification.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/data/models/therapist_overview.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/repositories/notifications_repository.dart';
import 'package:naivisense/features/center_head/providers/center_head_provider.dart';
import 'package:naivisense/features/center_head/screens/notifications_screen.dart';
import 'package:naivisense/features/center_head/widgets/compose_notification_form.dart';
import 'package:naivisense/features/center_head/widgets/notification_detail_pane.dart';

// -- Fixtures ----------------------------------------------------------

NotificationModel _notification({
  String id = 'n1',
  String type = 'session_reminder',
  String title = 'Upcoming session',
  String body = 'Aarav has a session tomorrow at 10am.',
  bool read = false,
}) {
  return NotificationModel(
    id: id,
    userId: 'ch1',
    type: type,
    title: title,
    body: body,
    read: read,
    createdAt: DateTime(2026, 1, 10),
  );
}

final _parents = [
  UserModel(id: 'p1', name: 'Priya Sharma', phone: '98765 00000', role: 'parent'),
];

final _therapists = [
  const TherapistOverview(
    id: 't1',
    name: 'Dr. Nair',
    phone: '98765 11111',
    specialties: ['Speech Therapy'],
    therapyMethods: ['Speech Therapy'],
    qualification: 'MSc Speech Pathology',
    yearsExperience: 8,
    children: [],
  ),
];

class _FakeNotificationsRepository implements NotificationsRepository {
  _FakeNotificationsRepository({List<NotificationModel>? initial, this.throwOnCreate = false})
      : _list = initial ?? [_notification()];

  List<NotificationModel> _list;
  final bool throwOnCreate;
  int markReadCalls = 0;
  int createCalls = 0;
  bool failNextRead = false;
  bool failMarkRead = false;
  String? lastMarkReadId;
  Map<String, dynamic>? lastCreatePayload;

  @override
  Future<List<NotificationModel>> getNotifications() async {
    if (failNextRead) {
      failNextRead = false;
      throw const AppException('Cannot reach the server.', code: 'CONNECTION_ERROR', retryable: true);
    }
    return _list;
  }

  @override
  Future<NotificationModel> markRead(String id) async {
    markReadCalls++;
    if (failMarkRead) throw const AppException('Could not mark the notification as read.', code: 'CONNECTION_ERROR');
    lastMarkReadId = id;
    _list = _list.map((n) => n.id == id
        ? NotificationModel(id: n.id, userId: n.userId, type: n.type, title: n.title, body: n.body, read: true, createdAt: n.createdAt)
        : n).toList();
    return _list.firstWhere((n) => n.id == id);
  }

  @override
  Future<NotificationModel> create(Map<String, dynamic> data) async {
    createCalls++;
    lastCreatePayload = data;
    if (throwOnCreate) throw Exception('network error');
    return _notification(id: 'new-n');
  }
}

List<Override> _providerOverrides(_FakeNotificationsRepository repo) => [
      notificationsRepositoryProvider.overrideWithValue(repo),
      allParentsProvider.overrideWith((ref) async => _parents),
      therapistsOverviewProvider.overrideWith((ref) async => _therapists),
    ];

Future<void> _pumpAt(WidgetTester tester, double width, Widget child, {List<Override> overrides = const []}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(overrides: overrides, child: MaterialApp(home: child)),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('failed inbox read can be retried successfully', (tester) async {
    final repo = _FakeNotificationsRepository()..failNextRead = true;
    await _pumpAt(tester, 390, const NotificationsScreen(), overrides: _providerOverrides(repo));
    expect(find.text('Cannot reach the server.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Upcoming session'), findsOneWidget);
    expect(find.text('Cannot reach the server.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed mark-read displays an error and keeps the unread action', (tester) async {
    final repo = _FakeNotificationsRepository()..failMarkRead = true;
    await _pumpAt(tester, 1280, const NotificationsScreen(), overrides: _providerOverrides(repo));
    await tester.tap(find.text('Mark as Read'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Could not mark the notification as read.'), findsOneWidget);
    expect(find.text('Mark as Read'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
  });
  // -- Inbox rendering: Direction B (Master-Detail) + search/filters ---------

  group('NotificationsScreen — inbox', () {
    testWidgets('Mobile: an unread notification expands to show a Mark as Read action', (
      tester,
    ) async {
      final repo = _FakeNotificationsRepository(initial: [_notification(read: false)]);
      await _pumpAt(tester, 390, const NotificationsScreen(), overrides: _providerOverrides(repo));

      expect(tester.takeException(), isNull);
      expect(find.text('Upcoming session'), findsOneWidget);
      expect(find.text('Mark as Read'), findsNothing); // collapsed by default

      await tester.tap(find.text('Upcoming session'));
      await tester.pumpAndSettle();

      expect(find.text('Mark as Read'), findsOneWidget);
    });

    testWidgets('A read notification shows no Mark as Read action once expanded', (tester) async {
      final repo = _FakeNotificationsRepository(initial: [_notification(read: true)]);
      await _pumpAt(tester, 390, const NotificationsScreen(), overrides: _providerOverrides(repo));

      await tester.tap(find.text('Upcoming session'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Mark as Read'), findsNothing);
    });

    testWidgets('Mobile: tapping Mark as Read calls the repository once and refreshes the list', (
      tester,
    ) async {
      final repo = _FakeNotificationsRepository(initial: [_notification(id: 'n1', read: false)]);
      await _pumpAt(tester, 390, const NotificationsScreen(), overrides: _providerOverrides(repo));

      await tester.tap(find.text('Upcoming session'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark as Read'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(repo.markReadCalls, 1);
      expect(repo.lastMarkReadId, 'n1');
    });

    testWidgets('Desktop: shows a detail pane with the type label and the full body', (tester) async {
      final repo = _FakeNotificationsRepository(initial: [_notification(read: false)]);
      await _pumpAt(tester, 1280, const NotificationsScreen(), overrides: _providerOverrides(repo));

      expect(tester.takeException(), isNull);
      // "Session Reminder" also appears as a filter chip label — scope to
      // the detail pane's own type badge specifically.
      expect(
        find.descendant(of: find.byType(NotificationDetailPane), matching: find.text('Session Reminder')),
        findsOneWidget,
      );
      // The row's own one-line snippet shows the same short body text too
      // (by design — that's the snippet) — scope to the detail pane to
      // confirm specifically *it* renders the full, untruncated body.
      expect(
        find.descendant(of: find.byType(NotificationDetailPane), matching: find.text('Aarav has a session tomorrow at 10am.')),
        findsOneWidget,
      );
      expect(find.text('Mark as Read'), findsOneWidget);
    });

    testWidgets('Desktop: tapping a different row focuses it in the detail pane', (tester) async {
      final repo = _FakeNotificationsRepository(initial: [
        _notification(id: 'n1', title: 'First notification', body: 'First body'),
        _notification(id: 'n2', title: 'Second notification', body: 'Second body'),
      ]);
      await _pumpAt(tester, 1280, const NotificationsScreen(), overrides: _providerOverrides(repo));

      Finder inDetailPane(String text) =>
          find.descendant(of: find.byType(NotificationDetailPane), matching: find.text(text));

      expect(inDetailPane('First body'), findsOneWidget);

      await tester.tap(find.text('Second notification'));
      await tester.pumpAndSettle();

      expect(inDetailPane('Second body'), findsOneWidget);
      expect(inDetailPane('First body'), findsNothing);
    });

    testWidgets('Shows a clean empty state when there are no notifications', (tester) async {
      final repo = _FakeNotificationsRepository(initial: []);
      await _pumpAt(tester, 390, const NotificationsScreen(), overrides: _providerOverrides(repo));

      expect(tester.takeException(), isNull);
      expect(find.text('No notifications yet'), findsOneWidget);
    });

    testWidgets('Searching matches a name mentioned in the title or body (Gmail-style substring search)', (
      tester,
    ) async {
      final repo = _FakeNotificationsRepository(initial: [
        _notification(id: 'n1', title: 'New alert raised for Aarav Mehta', body: 'Needs review.'),
        _notification(id: 'n2', title: 'Home plan updated', body: 'Revised for Ishaan Nair.'),
      ]);
      await _pumpAt(tester, 390, const NotificationsScreen(), overrides: _providerOverrides(repo));

      expect(find.text('New alert raised for Aarav Mehta'), findsOneWidget);
      expect(find.text('Home plan updated'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'Search notifications'), 'Ishaan');
      await tester.pumpAndSettle();

      expect(find.text('New alert raised for Aarav Mehta'), findsNothing);
      expect(find.text('Home plan updated'), findsOneWidget); // matched via body text
    });

    testWidgets('Filter chips narrow the list by type, beyond just All/Unread', (tester) async {
      final repo = _FakeNotificationsRepository(initial: [
        _notification(id: 'n1', type: 'session_reminder', title: 'Session reminder'),
        _notification(id: 'n2', type: 'alert_raised', title: 'Alert notice'),
      ]);
      await _pumpAt(tester, 390, const NotificationsScreen(), overrides: _providerOverrides(repo));

      expect(find.text('Session reminder'), findsOneWidget);
      expect(find.text('Alert notice'), findsOneWidget);

      // The filter chip row scrolls horizontally — bring the chip into
      // view before tapping it.
      await tester.ensureVisible(find.text('Alert Raised'));
      await tester.tap(find.text('Alert Raised'));
      await tester.pumpAndSettle();

      expect(find.text('Session reminder'), findsNothing);
      expect(find.text('Alert notice'), findsOneWidget);
    });

    for (final width in [390.0, 768.0, 1280.0]) {
      testWidgets('Renders without overflow at ${width.toInt()}px', (tester) async {
        final repo = _FakeNotificationsRepository(
          initial: [
            _notification(id: 'n1', read: false, type: 'alert_raised', title: 'Alert raised for Aarav Sharma'),
            _notification(id: 'n2', read: true, type: 'plan_updated', title: 'Home plan updated'),
          ],
        );
        await _pumpAt(tester, width, const NotificationsScreen(), overrides: _providerOverrides(repo));
        expect(tester.takeException(), isNull);
      });
    }
  });

  // -- Entry point (AppBar action vs FAB) -------------------------------------

  group('NotificationsScreen — New Notification entry point', () {
    testWidgets('Desktop shows an AppBar action, no FAB', (tester) async {
      await _pumpAt(tester, 1280, const NotificationsScreen(), overrides: _providerOverrides(_FakeNotificationsRepository()));
      expect(find.widgetWithText(FilledButton, 'New Notification'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
    });

    testWidgets('Mobile shows a FAB, no AppBar action', (tester) async {
      await _pumpAt(tester, 390, const NotificationsScreen(), overrides: _providerOverrides(_FakeNotificationsRepository()));
      expect(find.byType(FloatingActionButton), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'New Notification'), findsNothing);
    });

    testWidgets('Tapping the desktop action opens the compose dialog', (tester) async {
      await _pumpAt(tester, 1280, const NotificationsScreen(), overrides: _providerOverrides(_FakeNotificationsRepository()));
      await tester.tap(find.widgetWithText(FilledButton, 'New Notification'));
      await tester.pumpAndSettle();

      expect(find.text('Recipient'), findsOneWidget);
      expect(find.text('Notification Type'), findsOneWidget);
      expect(find.text('Title'), findsOneWidget);
    });
  });

  // -- ComposeNotificationForm: validation + submission -----------------------

  group('ComposeNotificationForm', () {
    Future<void> pumpForm(WidgetTester tester, _FakeNotificationsRepository repo, {VoidCallback? onDone}) async {
      await _pumpAt(
        tester,
        390,
        Scaffold(body: SingleChildScrollView(child: ComposeNotificationForm(onDone: onDone))),
        overrides: _providerOverrides(repo),
      );
    }

    testWidgets('Submitting empty shows required-field errors, no API call', (
      tester,
    ) async {
      final repo = _FakeNotificationsRepository();
      await pumpForm(tester, repo);

      await tester.tap(find.widgetWithText(ElevatedButton, 'Send Notification'));
      await tester.pumpAndSettle();

      expect(find.text('Recipient is required'), findsOneWidget);
      expect(find.text('Notification type is required'), findsOneWidget);
      expect(find.text('Title is required'), findsOneWidget);
      expect(find.text('Message is required'), findsOneWidget);
      expect(repo.createCalls, 0);
    });

    testWidgets('A valid submission (Parent recipient) calls create() with the correct payload', (
      tester,
    ) async {
      final repo = _FakeNotificationsRepository();
      var doneCalled = false;
      await pumpForm(tester, repo, onDone: () => doneCalled = true);

      // Parent is the default selected recipient kind — select the parent.
      final dropdowns = find.byType(DropdownButtonFormField<String>);
      await tester.tap(dropdowns.at(0)); // recipient
      await tester.pumpAndSettle();
      await tester.tap(find.text('Priya Sharma').last);
      await tester.pumpAndSettle();

      await tester.tap(dropdowns.at(1)); // type
      await tester.pumpAndSettle();
      await tester.tap(find.text('Session Reminder').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextFormField, 'e.g. Upcoming session reminder'), 'Session tomorrow');
      await tester.enterText(find.widgetWithText(TextFormField, 'Write the notification message'), 'Reminder: session at 10am.');

      await tester.tap(find.widgetWithText(ElevatedButton, 'Send Notification'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(repo.createCalls, 1);
      expect(repo.lastCreatePayload?['user_id'], 'p1');
      expect(repo.lastCreatePayload?['type'], 'session_reminder');
      expect(repo.lastCreatePayload?['title'], 'Session tomorrow');
      expect(repo.lastCreatePayload?['body'], 'Reminder: session at 10am.');
      expect(doneCalled, isTrue);
    });

    testWidgets('Switching to Therapist shows the therapist recipient list', (
      tester,
    ) async {
      final repo = _FakeNotificationsRepository();
      await pumpForm(tester, repo);

      await tester.tap(find.text('Therapist'));
      await tester.pumpAndSettle();

      final dropdowns = find.byType(DropdownButtonFormField<String>);
      await tester.tap(dropdowns.at(0));
      await tester.pumpAndSettle();

      expect(find.text('Dr. Nair').last, findsOneWidget);
    });

    testWidgets('A failed submission shows an inline error and does not call onDone', (
      tester,
    ) async {
      final repo = _FakeNotificationsRepository(throwOnCreate: true);
      var doneCalled = false;
      await pumpForm(tester, repo, onDone: () => doneCalled = true);

      final dropdowns = find.byType(DropdownButtonFormField<String>);
      await tester.tap(dropdowns.at(0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Priya Sharma').last);
      await tester.pumpAndSettle();

      await tester.tap(dropdowns.at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('General').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextFormField, 'e.g. Upcoming session reminder'), 'Test');
      await tester.enterText(find.widgetWithText(TextFormField, 'Write the notification message'), 'Test message');

      await tester.tap(find.widgetWithText(ElevatedButton, 'Send Notification'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(repo.createCalls, 1);
      expect(find.textContaining('Something went wrong. Please try again or contact support.'), findsOneWidget);
      expect(doneCalled, isFalse);
    });

    for (final width in [390.0, 768.0, 1280.0]) {
      testWidgets('Renders without overflow at ${width.toInt()}px', (tester) async {
        await _pumpAt(
          tester,
          width,
          Scaffold(body: SingleChildScrollView(child: const ComposeNotificationForm())),
          overrides: _providerOverrides(_FakeNotificationsRepository()),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });
}
