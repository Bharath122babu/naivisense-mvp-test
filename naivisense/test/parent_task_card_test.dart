// Regression coverage for a real rendering exception on the Parent Today
// tab: TaskCard's completed state painted a mint left-edge accent by
// giving the outer Border a different color/width on the left side than
// the other three, combined with a rounded `borderRadius` on the same
// BoxDecoration. Flutter refuses that combination at paint time —
// "A borderRadius can only be given on borders with uniform colors." —
// which only ever threw once a *completed* task actually rendered, so
// neither `flutter analyze` nor an incomplete-only render caught it.
//
// Fixed in `task_card.dart` by keeping the outer border uniform and
// layering the mint accent as a separate rounded-left strip. This test
// pumps TaskCard in both the incomplete and completed states, at all
// three approved breakpoints, so this exact class of bug fails loudly.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/features/parent/widget/task_card.dart';
import 'package:naivisense/features/parent/providers/parent_provider.dart';

final _task = HomePlanTask(
  taskId: 't1',
  title: 'Sound Imitation Game',
  description: 'Practice imitating sounds using household items.',
  icon: '🔊',
  timeOfDay: 'morning',
  scheduledTime: null,
  durationMin: 10,
  frequency: 'daily',
  daysOfWeek: const ['monday', 'wednesday', 'friday'],
  goals: const ['Increase vocalizations'],
  benefits: const ['Improves communication'],
  materials: const ['Toy animals'],
  instructions: const ['Model a sound, let the child imitate.'],
  targetCount: 1,
  notes: '',
);

class FailedTaskLog extends TaskLogNotifier {
  @override
  Future<bool> logTask({
    required String planId,
    required String taskId,
    String note = 'Completed',
  }) async {
    state = const TaskLogState(
      error: 'Connection lost. Completion was not saved.',
    );
    return false;
  }
}

Future<void> _pumpAt(
  WidgetTester tester,
  double width, {
  required bool logged,
  bool fail = false,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [if (fail) taskLogProvider.overrideWith(FailedTaskLog.new)],
      child: MaterialApp(
        builder: (context, body) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: body!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: TaskCard(
              task: _task,
              planId: 'p1',
              logged: logged,
              onLogged: () {},
              onUnlogged: () {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets(
      'TaskCard (incomplete) renders without error at ${width.toInt()}px',
      (tester) async {
        await _pumpAt(tester, width, logged: false);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'TaskCard (completed) renders without error at ${width.toInt()}px',
      (tester) async {
        await _pumpAt(tester, width, logged: true);
        expect(tester.takeException(), isNull);

        // Completed task shows the Undo affordance, not just a static check.
        expect(find.text('Undo'), findsOneWidget);
        expect(find.text('Mark done'), findsNothing);
      },
    );
  }

  testWidgets('TaskCard (incomplete) shows Mark done, not Undo', (
    tester,
  ) async {
    await _pumpAt(tester, 390, logged: false);
    expect(find.text('Mark done'), findsOneWidget);
    expect(find.text('Undo'), findsNothing);
  });
  for (final logged in [false, true]) {
    testWidgets(
      'Task actions stay usable at 320px and 2x text, completed=$logged',
      (tester) async {
        await _pumpAt(tester, 320, logged: logged, scale: 2);
        expect(tester.takeException(), isNull);
        expect(find.text(logged ? 'Undo' : 'Mark done'), findsOneWidget);
      },
    );
  }
  testWidgets(
    'A failed completion shows the server error and remains incomplete',
    (tester) async {
      await _pumpAt(tester, 390, logged: false, fail: true);
      await tester.tap(find.text('Mark done'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        find.text('Connection lost. Completion was not saved.'),
        findsOneWidget,
      );
      expect(find.text('Undo'), findsNothing);
      expect(find.text('Mark done'), findsOneWidget);
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();
    },
  );
}
