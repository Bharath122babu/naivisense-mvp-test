// Regression test for a QA-pass bug: `EditableHomePlan`'s title/description
// `TextField`s each had a brand-new `TextEditingController` constructed
// inline on every `build()` (never disposed), so any rebuild while a field
// had focus reset it back to the widget's original text and leaked the old
// controller. Fixed by hoisting both controllers to State fields, created
// once and disposed with the State.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/editable_home_plan.dart';
import 'package:naivisense/features/therapist/widgets/home/editable_home_plan.dart';

final _child = ChildModel(
  id: 'c1',
  name: 'Aarav Sharma',
  ageYears: 6,
  diagnosis: const ['ASD'],
  severity: 'mild',
  centerId: 'center1',
  therapists: const [],
  parentId: 'p1',
);

Widget _harness(EditableHomePlanModel plan) {
  return ProviderScope(
    child: MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: EditableHomePlan(
            child: _child,
            plan: plan,
            draftId: 'd1',
            onSaved: (_) {},
            onCancel: () {},
            onRegenerate: () {},
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'Typed text in the title field survives a rebuild instead of resetting',
    (tester) async {
      final plan = EditableHomePlanModel(title: 'Original Title');

      await tester.pumpWidget(_harness(plan));
      await tester.pumpAndSettle();

      final titleField = find.widgetWithText(TextField, 'Original Title');
      expect(titleField, findsOneWidget);

      await tester.enterText(titleField, 'Edited Title');
      await tester.pump();
      expect(find.text('Edited Title'), findsOneWidget);

      // Force a rebuild of the same element (same widget shape/type is
      // reused, not remounted) — this is exactly what used to happen on
      // every provider-driven rebuild (e.g. `state.loading` toggling)
      // and previously replaced the controller, snapping the field back
      // to `plan.title`'s original value.
      await tester.pumpWidget(_harness(plan));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Edited Title'), findsOneWidget);
      expect(find.text('Original Title'), findsNothing);
    },
  );

  testWidgets('Renders without error at 390/768/1280px', (tester) async {
    for (final width in [390.0, 768.0, 1280.0]) {
      tester.view.physicalSize = Size(width, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_harness(EditableHomePlanModel(title: 'Plan')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
