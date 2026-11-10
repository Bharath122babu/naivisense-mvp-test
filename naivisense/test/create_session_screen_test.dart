import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/features/therapist/widgets/session_type_selector.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
// Coverage for the redesigned Add Session form: same 5 fields
// (Select Child, Session Type, Date & Time, Duration, Session Mode) now
// grouped into ProfileCard sections, with a wider `sessionFormMaxWidth`
// content column (scoped to this screen — the app-wide `Responsive.
// formWidth` other screens use stays untouched). Desktop uses two
// purpose-grouped rows (row 1: Select Child, Date & Time, Session Mode;
// row 2: Session Type, Duration); tablet uses a 2-column grid with the
// odd fifth field (Duration) spanning full width on its own row; mobile
// stays single-column — this checks every field is still
// present/functional, the new grouping actually renders where intended,
// and the layout doesn't overflow; not the create-session business logic
// itself (unchanged, verified separately below via a real submit through
// a fake repository).
import 'package:flutter/material.dart';
import 'workflow_api_fixture.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/data/repositories/sessions_repository.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart';
import 'package:naivisense/features/therapist/screens/create_session_screen.dart';
import 'package:naivisense/shared/widgets/app_button.dart';

class _SessionAuth extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthState(
    status: AuthStatus.authenticated,
    user: UserModel(
      id: 't1',
      name: 'Test therapist',
      phone: '+919000000001',
      role: 'therapist',
    ),
  );
}

final _children = [
  ChildModel(
    id: 'c1',
    name: 'Aarav Sharma',
    ageYears: 6,
    diagnosis: const ['Speech Delay'],
    severity: 'mild',
    centerId: 'center1',
    therapists: const [
      TherapistAssignmentModel(therapistId: 't1', therapyType: 'speech'),
      TherapistAssignmentModel(therapistId: 't1', therapyType: 'ot'),
    ],
    parentId: 'p1',
  ),
  ChildModel(
    id: 'c2',
    name: 'Meera Krishnan',
    ageYears: 5,
    diagnosis: const ['ASD'],
    severity: 'moderate',
    centerId: 'center1',
    therapists: const [
      TherapistAssignmentModel(therapistId: 't1', therapyType: 'ot'),
      TherapistAssignmentModel(therapistId: 'other', therapyType: 'speech'),
    ],
    parentId: 'p2',
  ),
];

Future<void> _pumpAt(
  WidgetTester tester,
  double width, {
  ChildModel? preselected,
}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith(_SessionAuth.new),
        apiServiceProvider.overrideWithValue(WorkflowApiFixture()),
        therapistChildrenProvider.overrideWith((ref) async => _children),
      ],
      child: MaterialApp(
        home: CreateSessionScreen(preselectedChild: preselected),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'switching children removes the previous child’s therapy selection',
    (tester) async {
      await _pumpAt(tester, 390, preselected: _children.first);
      expect(
        tester
            .widget<SessionTypeSelector>(find.byType(SessionTypeSelector))
            .selectedType,
        'speech',
      );
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Meera Krishnan').last);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SessionTypeSelector>(find.byType(SessionTypeSelector))
            .selectedType,
        'ot',
      );
      expect(find.text('Speech Therapy'), findsNothing);
    },
  );

  testWidgets(
    'defaults to the clinician’s assigned therapy, not another clinician’s speech assignment',
    (tester) async {
      await _pumpAt(tester, 390, preselected: _children[1]);
      final selector = tester.widget<SessionTypeSelector>(
        find.byType(SessionTypeSelector),
      );
      expect(selector.selectedType, 'ot');
      expect(selector.sessionTypes.map((type) => type['key']), ['ot']);
      expect(find.text('Speech Therapy'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('without an assignment scheduling is blocked before a request', (
    tester,
  ) async {
    await _pumpAt(tester, 390);
    expect(tester.widget<AppButton>(find.byType(AppButton)).onPressed, isNull);
    expect(
      find.textContaining('Select a child to see assigned therapies'),
      findsOneWidget,
    );
  });

  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets('Renders without error at ${width.toInt()}px', (tester) async {
      await _pumpAt(tester, width, preselected: _children.first);
      expect(tester.takeException(), isNull);
      expect(find.text('Select Child'), findsOneWidget);
      expect(find.text('Session Type'), findsOneWidget);
      expect(find.text('Date & Time'), findsOneWidget);
      expect(find.text('Duration'), findsOneWidget);
      expect(find.text('Session Mode'), findsOneWidget);
      // Appears twice: the AppBar title and the sticky submit button.
      expect(find.text('Schedule Session'), findsNWidgets(2));
    });
  }

  testWidgets(
    'Desktop: row 1 is Select Child / Date & Time / Session Mode, row 2 is Session Type / Duration',
    (tester) async {
      await _pumpAt(tester, 1280, preselected: _children.first);
      expect(tester.takeException(), isNull);

      final childPos = tester.getTopLeft(find.text('Select Child'));
      final dateTimePos = tester.getTopLeft(find.text('Date & Time'));
      final modePos = tester.getTopLeft(find.text('Session Mode'));
      final typePos = tester.getTopLeft(find.text('Session Type'));
      final durationPos = tester.getTopLeft(find.text('Duration'));

      // Row 1: Select Child, Date & Time, Session Mode all share the same
      // y and run left to right in that order.
      expect(dateTimePos.dy, childPos.dy);
      expect(modePos.dy, childPos.dy);
      expect(dateTimePos.dx, greaterThan(childPos.dx));
      expect(modePos.dx, greaterThan(dateTimePos.dx));

      // Row 2: Session Type, Duration share the same y, below row 1, and
      // Session Type starts at the same x as row 1's first column.
      expect(typePos.dy, greaterThan(childPos.dy));
      expect(durationPos.dy, typePos.dy);
      expect(typePos.dx, childPos.dx);
      expect(durationPos.dx, greaterThan(typePos.dx));
    },
  );

  testWidgets(
    'Tablet: 2-column grid (Select Child/Date & Time, Session Mode/Session Type), Duration full width below',
    (tester) async {
      await _pumpAt(tester, 768, preselected: _children.first);
      expect(tester.takeException(), isNull);

      final childPos = tester.getTopLeft(find.text('Select Child'));
      final dateTimePos = tester.getTopLeft(find.text('Date & Time'));
      final modePos = tester.getTopLeft(find.text('Session Mode'));
      final typePos = tester.getTopLeft(find.text('Session Type'));
      final durationPos = tester.getTopLeft(find.text('Duration'));

      // Row 1: Select Child | Date & Time, side by side.
      expect(dateTimePos.dy, childPos.dy);
      expect(dateTimePos.dx, greaterThan(childPos.dx));

      // Row 2: Session Mode | Session Type, side by side, below row 1.
      expect(modePos.dy, greaterThan(childPos.dy));
      expect(typePos.dy, modePos.dy);
      expect(modePos.dx, childPos.dx);
      expect(typePos.dx, greaterThan(modePos.dx));

      // Duration: full width, on its own row below.
      expect(durationPos.dy, greaterThan(modePos.dy));
      expect(durationPos.dx, childPos.dx);
    },
  );

  testWidgets('Mobile keeps a single column (original field order)', (
    tester,
  ) async {
    await _pumpAt(tester, 390, preselected: _children.first);
    expect(tester.takeException(), isNull);
    final selectChildY = tester.getTopLeft(find.text('Select Child')).dy;
    final typeY = tester.getTopLeft(find.text('Session Type')).dy;
    final dateY = tester.getTopLeft(find.text('Date & Time')).dy;
    final durationY = tester.getTopLeft(find.text('Duration')).dy;
    final modeY = tester.getTopLeft(find.text('Session Mode')).dy;
    expect(selectChildY < typeY, isTrue);
    expect(typeY < dateY, isTrue);
    expect(dateY < durationY, isTrue);
    expect(durationY < modeY, isTrue);
  });

  testWidgets('Preselected child pre-fills the dropdown', (tester) async {
    await _pumpAt(tester, 390, preselected: _children.first);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Aarav Sharma'), findsOneWidget);
  });

  testWidgets('Close button pops with true', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_SessionAuth.new),
          apiServiceProvider.overrideWithValue(WorkflowApiFixture()),
          therapistChildrenProvider.overrideWith((ref) async => _children),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    final result = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const CreateSessionScreen(),
                      ),
                    );
                    // ignore: use_build_context_synchronously
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text('popped:$result')));
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Schedule Session'), findsNWidgets(2));
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('popped:true'), findsOneWidget);
  });

  // -- Session Type readability -----------------------------------------

  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets(
      'Assigned session types are fully readable (no ellipsis) at ${width.toInt()}px',
      (tester) async {
        await _pumpAt(tester, width, preselected: _children.first);
        expect(tester.takeException(), isNull);

        // Each session type label is present as its own Text widget and
        // none of them are configured to ellipsize (2-line wrap instead).
        for (final label in const ['Speech Therapy', 'Occupational Therapy']) {
          final finder = find.text(label);
          expect(finder, findsOneWidget);
          final textWidget = tester.widget<Text>(finder);
          expect(textWidget.overflow, isNot(TextOverflow.ellipsis));
        }
        expect(find.text('Behavioral Therapy'), findsNothing);
        expect(find.text('Special Education'), findsNothing);
      },
    );
  }

  // -- Error banner --------------------------------------------------

  testWidgets(
    'A submission error renders as a bordered banner above the submit button, not bare text',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeRepo = _FailingSessionsRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(_SessionAuth.new),
            apiServiceProvider.overrideWithValue(WorkflowApiFixture()),
            therapistChildrenProvider.overrideWith((ref) async => _children),
            sessionsRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: MaterialApp(
            home: CreateSessionScreen(preselectedChild: _children.first),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(AppButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save appointment'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.textContaining('Something went wrong scheduling this session.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.error_outline), findsOneWidget);

      // The error banner sits above (smaller dy than) the submit button,
      // never overlapping it.
      final errorY = tester
          .getBottomLeft(
            find.textContaining(
              'Something went wrong scheduling this session.',
            ),
          )
          .dy;
      final buttonY = tester.getTopLeft(find.byType(AppButton)).dy;
      expect(errorY, lessThanOrEqualTo(buttonY));
    },
  );

  // -- Full submit, unchanged payload -------------------------------------

  testWidgets(
    'Selecting every field and submitting sends the same payload shape and pops true on success',
    (tester) async {
      final fakeRepo = _RecordingSessionsRepository();

      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(_SessionAuth.new),
            apiServiceProvider.overrideWithValue(WorkflowApiFixture()),
            therapistChildrenProvider.overrideWith((ref) async => _children),
            sessionsRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      final result = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CreateSessionScreen(
                            preselectedChild: _children.first,
                          ),
                        ),
                      );
                      // ignore: use_build_context_synchronously
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text('popped:$result')));
                    },
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      // Session Type: pick Occupational Therapy.
      await tester.ensureVisible(find.text('Occupational Therapy'));
      await tester.tap(find.text('Occupational Therapy'));
      await tester.pump();

      // Session Mode: pick Online.
      await tester.ensureVisible(find.text('Online'));
      await tester.tap(find.text('Online'));
      await tester.pump();

      // Duration: pick 60 min.
      await tester.ensureVisible(find.text('60 min'));
      await tester.tap(find.text('60 min'));
      await tester.pump();

      // Date & Time keep their sensible defaults (an hour from now) —
      // exercising the pickers themselves belongs to their own widget,
      // not to this screen's business logic.

      await tester.ensureVisible(find.byType(AppButton));
      await tester.tap(find.byType(AppButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save appointment'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(fakeRepo.received, isNotNull);
      expect(fakeRepo.received!['child_id'], _children.first.id);
      expect(fakeRepo.received!['type'], 'ot');
      expect(fakeRepo.received!['mode'], 'online');
      expect(fakeRepo.received!['duration_min'], 60);
      expect(fakeRepo.received!.containsKey('scheduled_local'), isTrue);
      expect(find.text('popped:true'), findsOneWidget);
    },
  );
}

class _RecordingSessionsRepository extends SessionsRepository {
  _RecordingSessionsRepository() : super(ApiService());

  Map<String, dynamic>? received;

  @override
  Future<List<SessionModel>> getUpcoming() async => <SessionModel>[];

  @override
  Future<SessionModel> createSession(Map<String, dynamic> data) async {
    received = data;

    return SessionModel(
      id: 's1',
      childId: data['child_id'] as String,
      therapistId: 't1',
      scheduledAt: DateTime.parse(data['scheduled_local'] as String),
      endAt: DateTime.parse(
        data['scheduled_local'] as String,
      ).add(Duration(minutes: data['duration_min'] as int)),
      durationMin: data['duration_min'] as int,
      type: data['type'] as String,
      mode: data['mode'] as String,
      status: 'scheduled',
      hasPendingAttendance: false,
    );
  }
}

class _FailingSessionsRepository extends SessionsRepository {
  _FailingSessionsRepository() : super(ApiService());

  @override
  Future<List<SessionModel>> getUpcoming() async => <SessionModel>[];

  @override
  Future<SessionModel> createSession(Map<String, dynamic> data) async {
    throw const AppException('Something went wrong scheduling this session.');
  }
}
