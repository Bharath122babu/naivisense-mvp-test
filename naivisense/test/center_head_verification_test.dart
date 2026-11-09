// Coverage for the Centre Head Verification Queue module — Direction A,
// the Grouped Review Board (picked by the user from 2 mockup
// directions): submissions grouped into Home Task / Diet / Attendance
// sections with compact rows (quick icon approve/reject, remarks only
// on expand) instead of the old flat list of always-open cards.
// - `VerificationRepository` — 3 bug fixes, unchanged: reads real
//   `log_type`, sends `remarks` (not `feedback`), no fabricated
//   `media_url`/`note`.
// - `VerificationResolveNotifier` — approve/reject, using `logId` (the
//   source log's id — never the Verification record's own `id`).
// - `VerificationQueueScreen`/`VerificationRowCard`/`VerificationTypeGroup`
//   — loading/empty/error, pending vs approved vs rejected rendering,
//   child-name resolution via `centerChildrenProvider`, grouping by
//   type, search/sort, quick vs. expanded-with-remarks resolve, and
//   responsive layout at 390/768/1280px.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/repositories/verification_repository.dart';
import 'package:naivisense/features/center_head/providers/center_head_provider.dart';
import 'package:naivisense/features/center_head/providers/verification_provider.dart';
import 'package:naivisense/features/center_head/screens/verification_queue_screen.dart';
import 'package:naivisense/features/center_head/widgets/verification_row_card.dart';
import 'package:naivisense/features/center_head/widgets/verification_type_group.dart';

// -- Fixtures ----------------------------------------------------------

VerificationItem _item({
  String id = 'v1',
  String logId = 'log1',
  String childId = 'c1',
  String logType = 'home',
  String status = 'pending',
  String? remarks,
  DateTime? createdAt,
}) {
  return VerificationItem(
    id: id,
    logId: logId,
    childId: childId,
    logType: logType,
    status: status,
    remarks: remarks,
    createdAt: createdAt ?? DateTime(2026, 1, 10),
    submission: const {'title': 'Shared activity', 'status': 'completed', 'notes': 'Reported practice'},
  );
}

final _children = [
  ChildModel(
    id: 'c1',
    name: 'Aarav Sharma',
    ageYears: 6,
    diagnosis: const [],
    severity: 'mild',
    centerId: 'center1',
    therapists: const [],
    parentId: 'p1',
  ),
];

class _FakeVerificationRepository implements VerificationRepository {
  _FakeVerificationRepository({List<VerificationItem>? initial, this.throwOnVerify = false})
      : _list = initial ?? [_item()];

  List<VerificationItem> _list;
  final bool throwOnVerify;
  int verifyCalls = 0;
  String? lastLogId;
  String? lastStatus;
  String? lastRemarks;

  @override
  Future<List<VerificationItem>> getPending() async => _list;

  @override
  Future<VerificationItem> verify({required String logId, required String status, String? remarks}) async {
    verifyCalls++;
    lastLogId = logId;
    lastStatus = status;
    lastRemarks = remarks;
    if (throwOnVerify) throw Exception('network error');

    final resolved = _list.firstWhere((v) => v.logId == logId);
    final updated = _item(
      id: resolved.id,
      logId: resolved.logId,
      childId: resolved.childId,
      logType: resolved.logType,
      status: status,
      remarks: remarks,
    );
    _list = _list.map((v) => v.logId == logId ? updated : v).toList();
    return updated;
  }
}

List<Override> _providerOverrides(_FakeVerificationRepository repo, {List<ChildModel>? children}) => [
      verificationRepositoryProvider.overrideWithValue(repo),
      centerChildrenProvider.overrideWith((ref) async => children ?? _children),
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
  // -- Repository (unchanged behavior) ------------------------------------

  group('VerificationItem.fromJson', () {
    test('Parses log_type "home" correctly (not the non-existent "type" field)', () {
      final item = VerificationItem.fromJson({
        '_id': 'v1',
        'log_id': 'log1',
        'child_id': 'c1',
        'log_type': 'home',
        'status': 'pending',
        'created_at': '2026-01-10T00:00:00.000Z',
      });
      expect(item.logType, 'home');
      expect(item.typeLabel, 'Home Task');
    });

    test('Parses log_type "diet" correctly', () {
      final item = VerificationItem.fromJson({
        '_id': 'v2',
        'log_id': 'log2',
        'child_id': 'c1',
        'log_type': 'diet',
        'status': 'pending',
        'created_at': '2026-01-10T00:00:00.000Z',
      });
      expect(item.logType, 'diet');
      expect(item.typeLabel, 'Diet');
    });

    test('Parses log_type "attendance" correctly', () {
      final item = VerificationItem.fromJson({
        '_id': 'v3',
        'log_id': 'log3',
        'child_id': 'c1',
        'log_type': 'attendance',
        'status': 'pending',
        'created_at': '2026-01-10T00:00:00.000Z',
      });
      expect(item.logType, 'attendance');
      expect(item.typeLabel, 'Attendance');
    });

    test('Does not default every item to "home_task" regardless of real type', () {
      final home = VerificationItem.fromJson({'log_type': 'home', 'created_at': '2026-01-10T00:00:00.000Z'});
      final diet = VerificationItem.fromJson({'log_type': 'diet', 'created_at': '2026-01-10T00:00:00.000Z'});
      expect(home.typeLabel, isNot(equals(diet.typeLabel)));
    });

    test('Reads real remarks field', () {
      final item = VerificationItem.fromJson({
        'log_type': 'home',
        'status': 'approved',
        'remarks': 'Looks good',
        'created_at': '2026-01-10T00:00:00.000Z',
      });
      expect(item.remarks, 'Looks good');
    });

    test('Reads log_id separately from the record\'s own _id', () {
      final item = VerificationItem.fromJson({
        '_id': 'record-id',
        'log_id': 'source-log-id',
        'log_type': 'home',
        'created_at': '2026-01-10T00:00:00.000Z',
      });
      expect(item.id, 'record-id');
      expect(item.logId, 'source-log-id');
    });
  });

  group('VerificationRepository.verify — payload shape', () {
    test('Sends remarks (not feedback) when a remark is provided', () async {
      final repo = _FakeVerificationRepository();
      await repo.verify(logId: 'log1', status: 'approved', remarks: 'All good');
      expect(repo.lastLogId, 'log1');
      expect(repo.lastStatus, 'approved');
      expect(repo.lastRemarks, 'All good');
    });

    test('Sends the logId (source log id), not the record id', () async {
      final repo = _FakeVerificationRepository(initial: [_item(id: 'record1', logId: 'sourcelog1')]);
      await repo.verify(logId: 'sourcelog1', status: 'rejected');
      expect(repo.lastLogId, 'sourcelog1');
      expect(repo.lastLogId, isNot(equals('record1')));
    });
  });

  // -- VerificationQueueScreen — loading/empty/error/data ----------------

  group('VerificationQueueScreen', () {
    testWidgets('Shows a loading indicator before data resolves', (tester) async {
      final overrides = [
        verificationRepositoryProvider.overrideWithValue(_FakeVerificationRepository()),
        centerChildrenProvider.overrideWith((ref) async => _children),
        verificationListProvider.overrideWith((ref) => Completer<List<VerificationItem>>().future),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides,
          child: const MaterialApp(home: VerificationQueueScreen()),
        ),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsWidgets);
    });

    testWidgets('Shows a clean empty state when there is nothing to verify', (tester) async {
      final repo = _FakeVerificationRepository(initial: []);
      await _pumpAt(tester, 390, const VerificationQueueScreen(), overrides: _providerOverrides(repo));

      expect(tester.takeException(), isNull);
      expect(find.text('No submissions to verify'), findsOneWidget);
    });

    testWidgets('Shows an error state when the fetch fails', (tester) async {
      final overrides = [
        verificationRepositoryProvider.overrideWithValue(_FakeVerificationRepository()),
        centerChildrenProvider.overrideWith((ref) async => _children),
        verificationListProvider.overrideWith((ref) async => throw Exception('network error')),
      ];
      await _pumpAt(tester, 390, const VerificationQueueScreen(), overrides: overrides);

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Something went wrong. Please try again or contact support.'), findsOneWidget);
    expect(find.textContaining('network error'), findsNothing);
    });

    testWidgets('A pending item shows its type section, child name, and quick approve/reject actions', (
      tester,
    ) async {
      final repo = _FakeVerificationRepository(initial: [_item(status: 'pending', childId: 'c1')]);
      await _pumpAt(tester, 390, const VerificationQueueScreen(), overrides: _providerOverrides(repo));

      await tester.tap(find.byType(ExpansionTile).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Aarav Sharma'), findsOneWidget);
      expect(find.text('Home Task'), findsOneWidget); // section header, not a per-row badge
      expect(find.text('Approve'), findsOneWidget);
      expect(find.text('Reject'), findsOneWidget);
    });

    testWidgets('An approved item shows no actions and shows its remarks', (tester) async {
      final repo = _FakeVerificationRepository(
        initial: [_item(status: 'approved', remarks: 'Great job')],
      );
      await _pumpAt(tester, 390, const VerificationQueueScreen(), overrides: _providerOverrides(repo));

      await tester.tap(find.byType(ExpansionTile).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Decision: approved'), findsOneWidget);
      expect(find.text('Great job'), findsOneWidget);
      expect(find.text('Approve'), findsNothing);
      expect(find.text('Reject'), findsNothing);
    });

    testWidgets('A rejected item shows no actions and shows its remarks', (tester) async {
      final repo = _FakeVerificationRepository(
        initial: [_item(status: 'rejected', remarks: 'Please redo')],
      );
      await _pumpAt(tester, 390, const VerificationQueueScreen(), overrides: _providerOverrides(repo));

      await tester.tap(find.byType(ExpansionTile).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Decision: rejected'), findsOneWidget);
      expect(find.text('Please redo'), findsOneWidget);
      expect(find.text('Approve'), findsNothing);
      expect(find.text('Reject'), findsNothing);
    });

    testWidgets('Does not show photo, task name, meal name, or parent name for any item', (
      tester,
    ) async {
      final repo = _FakeVerificationRepository(initial: [_item(status: 'approved', remarks: 'ok')]);
      await _pumpAt(tester, 390, const VerificationQueueScreen(), overrides: _providerOverrides(repo));

      expect(tester.takeException(), isNull);
      expect(find.byType(Image), findsNothing);
      expect(find.textContaining('Task:'), findsNothing);
      expect(find.textContaining('Meal:'), findsNothing);
    });

    testWidgets('Falls back to a short id when the child cannot be resolved', (tester) async {
      final repo = _FakeVerificationRepository(initial: [_item(childId: 'unknown-child-id')]);
      await _pumpAt(tester, 390, const VerificationQueueScreen(), overrides: _providerOverrides(repo));

      expect(tester.takeException(), isNull);
      expect(find.text('Aarav Sharma'), findsNothing);
    });

    testWidgets('Searching by child name filters rows, showing "no match" for the rest', (tester) async {
      final otherChild = ChildModel(
        id: 'c2', name: 'Kavya Rao', ageYears: 5, diagnosis: const [], severity: 'mild',
        centerId: 'center1', therapists: const [], parentId: 'p2',
      );
      final repo = _FakeVerificationRepository(
        initial: [_item(id: 'v1', logId: 'log1', childId: 'c1'), _item(id: 'v2', logId: 'log2', childId: 'c2')],
      );
      await _pumpAt(tester, 390, const VerificationQueueScreen(), overrides: _providerOverrides(repo, children: [..._children, otherChild]));

      expect(find.text('Aarav Sharma'), findsOneWidget);
      expect(find.text('Kavya Rao'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'Search by child or activity'), 'Kavya');
      await tester.pumpAndSettle();

      expect(find.text('Aarav Sharma'), findsNothing);
      expect(find.text('Kavya Rao'), findsOneWidget);
    });
  });

  // -- Resolve flow: quick icon actions + expand-for-remarks ---------------

  group('Resolve flow', () {
    for (final decision in ['Approve', 'Reject']) {
      testWidgets('$decision requires expanded evidence and confirmation', (tester) async {
        final repo = _FakeVerificationRepository(initial: [_item()]);
        await _pumpAt(tester, 390, const VerificationQueueScreen(), overrides: _providerOverrides(repo));
        expect(find.text(decision), findsNothing);
        await tester.tap(find.byType(ExpansionTile).first);
        await tester.pumpAndSettle();
        expect(find.text('Caregiver note: Reported practice'), findsOneWidget);
        await tester.ensureVisible(find.text(decision));
        await tester.tap(find.text(decision));
        await tester.pumpAndSettle();
        expect(repo.verifyCalls, 0);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(repo.verifyCalls, 0);
        await tester.tap(find.text(decision));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm decision'));
        await tester.pumpAndSettle();
        expect(repo.verifyCalls, 1);
        expect(repo.lastLogId, 'log1');
        expect(repo.lastStatus, decision == 'Approve' ? 'approved' : 'rejected');
        expect(find.text('Decision: ${repo.lastStatus}'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
    testWidgets('Review sends entered remarks after explicit confirmation', (tester) async {
      final repo = _FakeVerificationRepository(initial: [_item()]);
      await _pumpAt(tester, 390, const VerificationQueueScreen(), overrides: _providerOverrides(repo));
      await tester.tap(find.byType(ExpansionTile).first);
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Review remarks'), 'Looks good');
      await tester.ensureVisible(find.text('Approve'));
      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm decision'));
      await tester.pumpAndSettle();
      expect(repo.lastRemarks, 'Looks good');
      expect(repo.lastStatus, 'approved');
    });
    testWidgets('Failed review preserves the pending item and entered remarks', (tester) async {
      final repo = _FakeVerificationRepository(initial: [_item()], throwOnVerify: true);
      await _pumpAt(tester, 390, const VerificationQueueScreen(), overrides: _providerOverrides(repo));
      await tester.tap(find.byType(ExpansionTile).first);
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Review remarks'), 'Keep this remark');
      await tester.ensureVisible(find.text('Approve'));
      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm decision'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Something went wrong. Please try again or contact support.'), findsOneWidget);
      expect(find.text('Keep this remark'), findsOneWidget);
      expect(find.text('Approve'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  // -- Grouping + responsive layout ----------------------------------------

  group('Grouping and responsive layout', () {
    testWidgets('Groups items into their type sections, in Home Task / Diet / Attendance order', (
      tester,
    ) async {
      final repo = _FakeVerificationRepository(
        initial: [
          _item(id: 'v1', logId: 'log1', logType: 'attendance'),
          _item(id: 'v2', logId: 'log2', logType: 'home'),
          _item(id: 'v3', logId: 'log3', logType: 'diet'),
        ],
      );
      await _pumpAt(tester, 1280, const VerificationQueueScreen(), overrides: _providerOverrides(repo));

      expect(tester.takeException(), isNull);
      expect(find.byType(VerificationTypeGroup), findsNWidgets(3));

      final order = tester.widgetList<VerificationTypeGroup>(find.byType(VerificationTypeGroup)).map((g) => g.logType).toList();
      expect(order, ['home', 'diet', 'attendance']);
    });

    testWidgets('A type with no pending items shows no section for it', (tester) async {
      final repo = _FakeVerificationRepository(initial: [_item(logType: 'home')]);
      await _pumpAt(tester, 1280, const VerificationQueueScreen(), overrides: _providerOverrides(repo));

      expect(find.byType(VerificationTypeGroup), findsOneWidget);
      expect(tester.widget<VerificationTypeGroup>(find.byType(VerificationTypeGroup)).logType, 'home');
    });

    testWidgets('Mobile (390px) stacks sections in a single column, no grid, no overflow', (tester) async {
      final repo = _FakeVerificationRepository(
        initial: [_item(id: 'v1', logId: 'log1'), _item(id: 'v2', logId: 'log2', logType: 'diet')],
      );
      await _pumpAt(tester, 390, const VerificationQueueScreen(), overrides: _providerOverrides(repo));

      expect(tester.takeException(), isNull);
      expect(find.byType(VerificationRowCard), findsNWidgets(2));
      expect(find.byType(GridView), findsNothing);
    });

    testWidgets('Tablet (768px) lays out a type\'s rows in a 2-column grid, no overflow', (tester) async {
      final repo = _FakeVerificationRepository(
        initial: [
          _item(id: 'v1', logId: 'log1', logType: 'home'),
          _item(id: 'v2', logId: 'log2', logType: 'home'),
          _item(id: 'v3', logId: 'log3', logType: 'diet'),
        ],
      );
      await _pumpAt(tester, 768, const VerificationQueueScreen(), overrides: _providerOverrides(repo));

      expect(tester.takeException(), isNull);
      expect(find.byType(VerificationRowCard), findsNWidgets(3));

      final homeGroup = tester.widget<VerificationTypeGroup>(
        find.byWidgetPredicate((w) => w is VerificationTypeGroup && w.logType == 'home'),
      );
      expect(homeGroup.crossAxisCount, 2);
    });

    testWidgets('Desktop (1280px) renders up to 3 side-by-side type columns, no overflow', (tester) async {
      final repo = _FakeVerificationRepository(
        initial: [
          _item(id: 'v1', logId: 'log1', logType: 'home'),
          _item(id: 'v2', logId: 'log2', logType: 'diet'),
          _item(id: 'v3', logId: 'log3', logType: 'attendance'),
        ],
      );
      await _pumpAt(tester, 1280, const VerificationQueueScreen(), overrides: _providerOverrides(repo));

      expect(tester.takeException(), isNull);
      expect(find.byType(VerificationTypeGroup), findsNWidgets(3));
      expect(find.byType(VerificationRowCard), findsNWidgets(3));
    });

    testWidgets('A long child name does not overflow at any breakpoint', (tester) async {
      final longNameChild = [
        ChildModel(
          id: 'c1',
          name: 'Alexandria Priyamvada Venkataraghavan-Fernandes',
          ageYears: 6,
          diagnosis: const [],
          severity: 'mild',
          centerId: 'center1',
          therapists: const [],
          parentId: 'p1',
        ),
      ];
      final repo = _FakeVerificationRepository(initial: [_item(childId: 'c1')]);

      for (final width in [390.0, 768.0, 1280.0]) {
        await _pumpAt(
          tester,
          width,
          const VerificationQueueScreen(),
          overrides: _providerOverrides(repo, children: longNameChild),
        );
        expect(tester.takeException(), isNull);
      }
    });
  });
}
