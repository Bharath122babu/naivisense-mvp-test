// Coverage for the Centre Head "Manage Enrollments" screen — Direction B
// (Unified Data Table Admin, picked by the user), which now fully
// replaces the old raw key/value "Application Settings" screen at the
// same `/center-head/settings` route.
//
// - Active roster: children/therapists/parents merged into one list,
//   searchable and filterable by type, with live counts.
// - Recently Deleted: the same shape, toggled via the segmented control,
//   showing a "days left" countdown and a Restore action instead of
//   Edit/Delete.
// - Delete goes through a confirmation dialog before calling the
//   repository (soft delete, not immediate).
// - Responsive at 390/768/1280px.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/therapist_overview.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/repositories/children_repository.dart';
import 'package:naivisense/data/repositories/users_repository.dart';
import 'package:naivisense/features/center_head/providers/center_head_provider.dart';
import 'package:naivisense/features/center_head/screens/settings_screen.dart';

// -- Fixtures ----------------------------------------------------------

ChildModel _child({
  String id = 'c1',
  String name = 'Aarav Sharma',
  String? parentName = 'Priya Sharma',
  DateTime? deletedAt,
}) {
  return ChildModel(
    id: id,
    name: name,
    ageYears: 6,
    diagnosis: const ['ASD'],
    severity: 'mild',
    centerId: 'center1',
    therapists: const [],
    parentId: 'p1',
    parentName: parentName,
    deletedAt: deletedAt,
  );
}

TherapistOverview _therapist({String id = 't1', String name = 'Dr. Sneha Rao'}) {
  return TherapistOverview(
    id: id,
    name: name,
    phone: '+919999900001',
    specialties: const ['Speech Delay'],
    therapyMethods: const ['Speech Therapy'],
    qualification: 'MSc SLP',
    yearsExperience: 5,
    children: const [],
  );
}

UserModel _parentUser({String id = 'p1', String name = 'Priya Sharma', DateTime? deletedAt}) {
  return UserModel(id: id, name: name, phone: '+919999900002', role: 'parent', deletedAt: deletedAt);
}

UserModel _therapistUser({String id = 't1', String name = 'Dr. Sneha Rao', DateTime? deletedAt}) {
  return UserModel(id: id, name: name, phone: '+919999900001', role: 'therapist', deletedAt: deletedAt);
}

class _FakeChildrenRepository implements ChildrenRepository {
  int deleteCalls = 0;
  int restoreCalls = 0;
  String? lastDeletedId;
  String? lastRestoredId;

  @override
  Future<void> deleteChild(String id) async {
    deleteCalls++;
    lastDeletedId = id;
  }

  @override
  Future<ChildModel> restoreChild(String id) async {
    restoreCalls++;
    lastRestoredId = id;
    return _child(id: id);
  }

  @override
  Future<List<ChildModel>> getDeletedChildren() async => [];

  @override
  Future<ChildModel> getChild(String id) async => _child(id: id);

  @override
  Future<Map<String, dynamic>> getChildRaw(String id) async => {'_id': id};

  @override
  Future<List<ChildModel>> getChildren() async => [];

  @override
  Future<ChildModel> createChild(Map<String, dynamic> data) async => _child();

  @override
  Future<ChildModel> updateChild(String id, Map<String, dynamic> data) async => _child(id: id);
}

class _FakeUsersRepository implements UsersRepository {
  int deleteCalls = 0;
  int restoreCalls = 0;
  String? lastDeletedId;
  String? lastRestoredId;

  @override
  Future<void> deleteUser(String id) async {
    deleteCalls++;
    lastDeletedId = id;
  }

  @override
  Future<UserModel> restoreUser(String id) async {
    restoreCalls++;
    lastRestoredId = id;
    return _therapistUser(id: id);
  }

  @override
  Future<List<UserModel>> getDeletedUsers(String role) async => [];

  @override
  Future<Map<String, dynamic>> getUserRaw(String id) async => {'_id': id};

  @override
  Future<UserModel> updateUser(String id, Map<String, dynamic> data) async => _therapistUser(id: id);
}

List<Override> _providerOverrides({
  List<ChildModel>? activeChildren,
  List<TherapistOverview>? activeTherapists,
  List<UserModel>? activeParents,
  List<ChildModel>? deletedChildren,
  List<UserModel>? deletedTherapists,
  List<UserModel>? deletedParents,
  _FakeChildrenRepository? childrenRepo,
  _FakeUsersRepository? usersRepo,
}) {
  return [
    centerChildrenProvider.overrideWith((ref) async => activeChildren ?? [_child()]),
    therapistsOverviewProvider.overrideWith((ref) async => activeTherapists ?? [_therapist()]),
    allParentsProvider.overrideWith((ref) async => activeParents ?? [_parentUser()]),
    deletedChildrenProvider.overrideWith((ref) async => deletedChildren ?? []),
    deletedTherapistsProvider.overrideWith((ref) async => deletedTherapists ?? []),
    deletedParentsProvider.overrideWith((ref) async => deletedParents ?? []),
    childrenRepositoryProvider.overrideWithValue(childrenRepo ?? _FakeChildrenRepository()),
    usersRepositoryProvider.overrideWithValue(usersRepo ?? _FakeUsersRepository()),
  ];
}

Future<void> _pumpAt(WidgetTester tester, double width, {List<Override> overrides = const []}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(overrides: overrides, child: const MaterialApp(home: SettingsScreen())),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('ManageEnrollmentsScreen — active roster', () {
    testWidgets('Shows the merged children/therapists/parents roster', (tester) async {
      await _pumpAt(tester, 1280, overrides: _providerOverrides());
      expect(find.text('Aarav Sharma'), findsOneWidget);
      expect(find.text('Dr. Sneha Rao'), findsOneWidget);
      expect(find.text('Priya Sharma'), findsOneWidget);
    });

    testWidgets('Searching filters by name', (tester) async {
      await _pumpAt(tester, 1280, overrides: _providerOverrides());
      await tester.enterText(find.byType(TextField).first, 'Sneha');
      await tester.pumpAndSettle();
      expect(find.text('Dr. Sneha Rao'), findsOneWidget);
      expect(find.text('Aarav Sharma'), findsNothing);
    });

    testWidgets('Type filter narrows the list to just Children', (tester) async {
      await _pumpAt(tester, 1280, overrides: _providerOverrides());
      await tester.tap(find.text('Children'));
      await tester.pumpAndSettle();
      expect(find.text('Aarav Sharma'), findsOneWidget);
      expect(find.text('Dr. Sneha Rao'), findsNothing);
    });

    testWidgets('Shows a clean empty state when nothing is enrolled', (tester) async {
      await _pumpAt(
        tester,
        1280,
        overrides: _providerOverrides(activeChildren: [], activeTherapists: [], activeParents: []),
      );
      expect(find.text('No enrollments yet'), findsOneWidget);
    });

    testWidgets('Renders without overflow at 390px', (tester) async {
      await _pumpAt(tester, 390, overrides: _providerOverrides());
      expect(tester.takeException(), isNull);
    });

    testWidgets('Renders without overflow at 768px', (tester) async {
      await _pumpAt(tester, 768, overrides: _providerOverrides());
      expect(tester.takeException(), isNull);
    });

    testWidgets('Renders without overflow at 1280px', (tester) async {
      await _pumpAt(tester, 1280, overrides: _providerOverrides());
      expect(tester.takeException(), isNull);
    });

    testWidgets('A large roster scrolls on desktop instead of overflowing the table', (tester) async {
      // Regression test: a real centre's roster (18 children, 7
      // therapists, 15 parents) doesn't fit a fixed-height desktop
      // viewport — the table's own `Column` doesn't scroll, so without
      // a `SingleChildScrollView` wrapping it this overflowed by ~1400px
      // in production. A handful of fixture rows never exercised this;
      // this test needs enough rows to actually exceed the viewport.
      final manyChildren = List.generate(18, (i) => _child(id: 'c$i', name: 'Child $i'));
      final manyTherapists = List.generate(7, (i) => _therapist(id: 't$i', name: 'Therapist $i'));
      final manyParents = List.generate(15, (i) => _parentUser(id: 'p$i', name: 'Parent $i'));
      await _pumpAt(
        tester,
        1280,
        overrides: _providerOverrides(
          activeChildren: manyChildren,
          activeTherapists: manyTherapists,
          activeParents: manyParents,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(SingleChildScrollView), findsWidgets);
    });
  });

  group('ManageEnrollmentsScreen — delete flow', () {
    testWidgets('Tapping delete shows a confirmation dialog naming the 30-day rule', (tester) async {
      await _pumpAt(tester, 1280, overrides: _providerOverrides());
      await tester.tap(find.byIcon(Icons.delete_outline).first);
      await tester.pumpAndSettle();
      expect(find.textContaining('30 days'), findsWidgets);
    });

    testWidgets('Confirming delete calls the repository and shows a snackbar', (tester) async {
      final childrenRepo = _FakeChildrenRepository();
      await _pumpAt(tester, 1280, overrides: _providerOverrides(childrenRepo: childrenRepo));

      await tester.tap(find.byIcon(Icons.delete_outline).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move to Recently Deleted'));
      await tester.pumpAndSettle();

      expect(childrenRepo.deleteCalls, 1);
      expect(childrenRepo.lastDeletedId, 'c1');
      expect(find.textContaining('moved to Recently Deleted'), findsOneWidget);
    });

    testWidgets('Cancelling the dialog does not call the repository', (tester) async {
      final childrenRepo = _FakeChildrenRepository();
      await _pumpAt(tester, 1280, overrides: _providerOverrides(childrenRepo: childrenRepo));

      await tester.tap(find.byIcon(Icons.delete_outline).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(childrenRepo.deleteCalls, 0);
    });
  });

  group('ManageEnrollmentsScreen — Recently Deleted', () {
    testWidgets('Toggling to Recently Deleted shows deleted entries with a countdown', (tester) async {
      final deletedChild = _child(id: 'c2', name: 'Rahul Sharma', deletedAt: DateTime.now().subtract(const Duration(days: 3)));
      await _pumpAt(tester, 1280, overrides: _providerOverrides(deletedChildren: [deletedChild]));

      await tester.tap(find.text('Recently Deleted'));
      await tester.pumpAndSettle();

      expect(find.text('Rahul Sharma'), findsOneWidget);
      expect(find.textContaining('days left'), findsWidgets);
      expect(find.text('Restore'), findsWidgets);
    });

    testWidgets('Shows the "nothing in Recently Deleted" empty state', (tester) async {
      await _pumpAt(tester, 1280, overrides: _providerOverrides());
      await tester.tap(find.text('Recently Deleted'));
      await tester.pumpAndSettle();
      expect(find.text('Nothing in Recently Deleted'), findsOneWidget);
    });

    testWidgets('Tapping Restore calls the repository and shows a snackbar', (tester) async {
      final childrenRepo = _FakeChildrenRepository();
      final deletedChild = _child(id: 'c2', name: 'Rahul Sharma', deletedAt: DateTime.now().subtract(const Duration(days: 3)));
      await _pumpAt(
        tester,
        1280,
        overrides: _providerOverrides(deletedChildren: [deletedChild], childrenRepo: childrenRepo),
      );

      await tester.tap(find.text('Recently Deleted'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();

      expect(childrenRepo.restoreCalls, 1);
      expect(childrenRepo.lastRestoredId, 'c2');
      expect(find.text('Rahul Sharma restored'), findsOneWidget);
    });

    testWidgets('A therapist deleted just now shows a green "days left" chip, not a crash', (tester) async {
      final deletedTherapist = _therapistUser(id: 't2', name: 'Dr. Manoj Iyer', deletedAt: DateTime.now());
      await _pumpAt(tester, 1280, overrides: _providerOverrides(deletedTherapists: [deletedTherapist]));

      await tester.tap(find.text('Recently Deleted'));
      await tester.pumpAndSettle();

      expect(find.text('Dr. Manoj Iyer'), findsOneWidget);
      expect(find.text('30 days left'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
