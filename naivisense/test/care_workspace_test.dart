import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/parent/providers/parent_provider.dart';
import 'package:naivisense/features/parent/screens/child_detail_screen.dart';
import 'package:naivisense/features/parent/screens/parent_home_screen.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart';
import 'package:naivisense/features/therapist/screens/therapist_child_profile_screen.dart';
import 'package:naivisense/features/care/care_workspace.dart';
import 'package:naivisense/shared/widgets/child_directory.dart';

ChildModel child(
  int index, {
  List<TherapistAssignmentModel> therapists = const [],
}) => ChildModel(
  id: 'child-$index',
  name: 'Child $index',
  parentName: 'Parent $index',
  centerId: 'centre',
  parentId: 'parent',
  ageYears: 6,
  severity: 'mild',
  diagnosis: ['Speech delay'],
  therapists: therapists,
);

class ParentAuth extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthState(
    status: AuthStatus.authenticated,
    user: UserModel(id: 'parent', name: 'Parent', phone: '', role: 'parent'),
  );
}

class TherapistAuth extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthState(
    status: AuthStatus.authenticated,
    user: UserModel(
      id: 'therapist',
      name: 'Therapist',
      phone: '',
      role: 'therapist',
    ),
  );
}

class FeedbackApi extends ApiService {
  final reads = <String>[];
  bool fail = false;
  bool pendingSession = false;
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? params,
  }) async {
    reads.add(path);
    if (fail) {
      throw const AppException(
        'Connection unavailable',
        code: 'CONNECTION_ERROR',
      );
    }
    final Object data = path == '/session-feedback/mine'
        ? [
            {
              '_id': 'review',
              'session_id': 'session',
              'child_name': 'Child 1',
              'rating': 4,
              'comment': 'Helpful practice',
              'reply': 'Thank you for the feedback',
            },
          ]
        : path.endsWith('/summary')
        ? {'count': 0, 'average_rating': null}
        : pendingSession && path == '/session-feedback/pending'
        ? [
            {
              '_id': 'session',
              'type': 'ot',
              'status': 'completed',
              'child_name': 'Child 1',
            },
          ]
        : [];
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: data as T,
    );
  }
}

void phone(WidgetTester tester, {double scale = 1}) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets(
    '200 children render a bounded page and search the entire directory',
    (tester) async {
      phone(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ChildDirectory(
                children: List.generate(200, child),
                cardBuilder: (c) => ListTile(title: Text(c.name)),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(ListTile), findsNWidgets(6));
      expect(find.text('1–6 of 200 children'), findsOneWidget);
      await tester.tap(find.text('Next children'));
      await tester.pump();
      expect(find.text('7–12 of 200 children'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Child 199');
      await tester.pump();
      expect(find.byType(ListTile), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ListTile),
          matching: find.text('Child 199'),
        ),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'nobody');
      await tester.pump();
      expect(find.text('No children match your search.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final clinical in [false, true]) {
    testWidgets(
      '${clinical ? 'therapist' : 'parent'} navigation loads destinations lazily and scopes feedback',
      (tester) async {
        phone(tester);
        final api = FeedbackApi();
        var childrenReads = 0;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith(
                clinical ? TherapistAuth.new : ParentAuth.new,
              ),
              apiServiceProvider.overrideWithValue(api),
              parentChildrenProvider.overrideWith((ref) async {
                childrenReads++;
                return [child(1)];
              }),
              therapistChildrenProvider.overrideWith((ref) async {
                childrenReads++;
                return [child(2)];
              }),
            ],
            child: MaterialApp(
              home: CareWorkspace(
                clinical: clinical,
                home: const Text('Care home'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(childrenReads, 0);
        expect(api.reads, isEmpty);
        await tester.tap(find.text('AI Workspace'));
        await tester.pumpAndSettle();
        expect(childrenReads, 1);
        expect(find.text('Start with a child'), findsOneWidget);
        final open = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Open child AI chat'),
        );
        expect(open.onPressed, isNull);
        await tester.tap(
          find.text(clinical ? 'Reviews & Feedback' : 'Feedback & Requests'),
        );
        await tester.pumpAndSettle();
        expect(
          api.reads,
          contains(
            clinical ? '/session-feedback' : '/session-feedback/pending',
          ),
        );
        if (!clinical) {
          await tester.tap(find.text('Submitted reviews'));
          await tester.pumpAndSettle();
          expect(api.reads, contains('/session-feedback/mine'));
          expect(api.reads, isNot(contains('/session-feedback')));
          expect(find.text('4 / 5 stars'), findsOneWidget);
          expect(
            find.textContaining('Thank you for the feedback'),
            findsOneWidget,
          );
        }
        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();
        expect(find.text('Care home'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'parent Plan deep link only loads Plan resources and refresh reloads the plan',
    (tester) async {
      phone(tester);
      var historyReads = 0;
      var plans = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(ParentAuth.new),
            parentActivePlanProvider.overrideWith((ref, id) async {
              plans++;
              return null;
            }),
            parentDietPlanProvider.overrideWith((ref, id) async => null),
            parentGoalsProvider.overrideWith((ref, id) async => []),
            parentScheduledSessionProvider.overrideWith((ref, id) async => []),
            parentSessionsProvider.overrideWith((ref, id) async {
              historyReads++;
              return [];
            }),
            parentAssessmentProvider.overrideWith((ref, id) async => null),
          ],
          child: MaterialApp(
            home: ChildDetailScreen(child: child(1), initialTab: 2),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 2);
      expect(historyReads, 0);
      expect(plans, 1);
      expect(find.byType(NestedScrollView), findsNothing);
      expect(find.text('Child 1'), findsOneWidget);
      await tester.tap(find.byTooltip('Refresh child records'));
      await tester.pumpAndSettle();
      expect(plans, 2);
      await tester.tap(find.text('Progress'));
      await tester.pumpAndSettle();
      expect(historyReads, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('therapist opens Today without fetching plans or AI drafts', (
    tester,
  ) async {
    phone(tester);
    var planReads = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(TherapistAuth.new),
          therapistChildSessionsProvider.overrideWith((ref, id) async => []),
          therapistChildNextSessionProvider.overrideWith(
            (ref, id) async => null,
          ),
          therapistChildPlanProvider.overrideWith((ref, id) async {
            planReads++;
            return null;
          }),
        ],
        child: MaterialApp(home: TherapistChildProfileScreen(child: child(2))),
      ),
    );
    await tester.pumpAndSettle();
    expect(planReads, 0);
    expect(find.byType(NestedScrollView), findsNothing);
    expect(find.text('Child 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('editing state is isolated for each child', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(
      identical(
        container.read(homePlanProvider('one').notifier),
        container.read(homePlanProvider('two').notifier),
      ),
      isFalse,
    );
    expect(
      identical(
        container.read(dietPlanProvider('one').notifier),
        container.read(dietPlanProvider('two').notifier),
      ),
      isFalse,
    );
  });

  testWidgets(
    'Home refresh reloads care data and saved task completion together',
    (tester) async {
      phone(tester);
      final semantics = tester.ensureSemantics();
      try {
        var plans = 0, logs = 0, sessions = 0, alerts = 0;
        final plan = HomePlanModel.fromJson({
          '_id': 'plan',
          'child_id': 'child-1',
          'title': 'Published practice',
          'start_date': '2026-01-01',
          'end_date': '2027-01-01',
          'is_active': true,
          'tasks': [
            {
              'task_id': 'practice',
              'title': 'Practice',
              'frequency': 'daily',
              'target_count': 1,
            },
          ],
        });
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith(ParentAuth.new),
              parentChildrenProvider.overrideWith(
                (ref) async => [
                  child(
                    1,
                    therapists: const [
                      TherapistAssignmentModel(
                        therapistId: 'ot-person',
                        therapyType: 'ot',
                        therapistName: 'Occupational therapist',
                      ),
                      TherapistAssignmentModel(
                        therapistId: 'speech-person',
                        therapyType: 'speech',
                        therapistName: 'Speech therapist',
                      ),
                    ],
                  ),
                ],
              ),
              parentTodayClockProvider.overrideWith(
                (ref) => Stream.value(DateTime(2026, 11, 7)),
              ),
              parentActivePlanProvider.overrideWith((ref, id) async {
                plans++;
                return plan;
              }),
              parentTaskLogsProvider.overrideWith((ref, id) async {
                logs++;
                return [];
              }),
              parentUpcomingSessionsProvider.overrideWith((ref, id) async {
                sessions++;
                return [
                  SessionModel(
                    id: 'next',
                    childId: id,
                    therapistId: 'speech-person',
                    scheduledAt: DateTime.now().add(const Duration(days: 2)),
                    durationMin: 45,
                    endAt: DateTime.now().add(
                      const Duration(days: 2, minutes: 45),
                    ),
                    hasPendingAttendance: false,
                    type: 'speech',
                    mode: 'offline',
                    status: 'scheduled',
                  ),
                ];
              }),
              parentAlertsProvider.overrideWith((ref, id) async {
                alerts++;
                return [];
              }),
            ],
            child: const MaterialApp(home: ParentHomeScreen()),
          ),
        );
        await tester.pumpAndSettle();
        expect((plans, logs, sessions, alerts), (1, 1, 1, 1));
        expect(find.text('Tasks left today'), findsOneWidget);
        expect(find.text('No active plan'), findsNothing);
        expect(
          find.text('Child · Speech Therapy with Speech therapist'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Speech Therapy with Occupational therapist'),
          findsNothing,
        );
        await tester.tap(find.byTooltip('Refresh care data'));
        await tester.pumpAndSettle();
        expect((plans, logs, sessions, alerts), (2, 2, 2, 2));
        await tester.ensureVisible(
          find.widgetWithText(OutlinedButton, "Open Child's plan"),
        );
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel("Open Child's plan"), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'Feedback read failure offers retry and recovers without writing',
    (tester) async {
      phone(tester);
      final api = FeedbackApi()..fail = true;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(ParentAuth.new),
            apiServiceProvider.overrideWithValue(api),
          ],
          child: const MaterialApp(
            home: CareWorkspace(home: Text('Care home'), clinical: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Feedback & Requests'));
      await tester.pumpAndSettle();
      expect(find.text('Retry loading'), findsOneWidget);
      api.fail = false;
      await tester.tap(find.text('Retry loading'));
      await tester.pumpAndSettle();
      expect(find.text('Retry loading'), findsNothing);
      expect(
        find.text('No completed sessions are waiting for your review.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Feedback uses readable therapy names and statuses', (
    tester,
  ) async {
    phone(tester);
    final api = FeedbackApi()..pendingSession = true;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(ParentAuth.new),
          apiServiceProvider.overrideWithValue(api),
        ],
        child: const MaterialApp(
          home: CareWorkspace(home: Text('Care home'), clinical: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Feedback & Requests'));
    await tester.pumpAndSettle();
    expect(find.text('Occupational Therapy'), findsOneWidget);
    expect(find.textContaining('Completed'), findsOneWidget);
    expect(find.text('ot'), findsNothing);
  });
}
