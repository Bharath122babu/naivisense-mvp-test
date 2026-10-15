import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/repositories/children_repository.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/features/center_head/providers/enrollment_provider.dart';
import 'package:naivisense/features/center_head/screens/enrollment_wizard_screen.dart';
import 'package:naivisense/features/center_head/widgets/selectable_card_group.dart';
import 'package:naivisense/features/center_head/widgets/therapist_dropdown.dart';
import 'package:naivisense/features/center_head/widgets/schedule_picker.dart';

class CapturingEnrollment extends EnrollmentNotifier {
  Map<String, dynamic>? payload;
  @override
  Future<bool> submit(Map<String, dynamic> payload) async {
    this.payload = payload;
    return false;
  }
}

class LegacyChildRepository extends ChildrenRepository {
  LegacyChildRepository() : super(ApiService());
  @override
  Future<Map<String, dynamic>> getChildRaw(String id) async => {
    '_id': id,
    'name': 'Test Child',
    'dob': '2018-01-05',
    'gender': 'girl',
    'parent_id': parent.id,
    'diagnosis': ['ASD'],
    'therapy_targets': ['Speech & Language'],
    'home_context': {'primary_caregiver': 'Aunt'},
    'consent_record': {'given_by': 'Aunt', 'confirmed': true},
  };
}

const parent = UserModel(
  id: 'parent-1',
  name: 'Test Parent',
  phone: '+919000000123',
  role: 'parent',
);

Future<void> pumpWizard(
  WidgetTester tester, {
  double width = 390,
  bool failParents = false,
  CapturingEnrollment? enrollment,
  bool legacyChild = false,
}) async {
  tester.view.physicalSize = Size(width, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (enrollment != null)
          enrollmentProvider.overrideWith(() => enrollment),
        if (legacyChild)
          childrenRepositoryProvider.overrideWithValue(LegacyChildRepository()),
        therapistsProvider.overrideWith(
          (ref) async => [
            const UserModel(
              id: 'therapist-1',
              name: 'Test Therapist',
              phone: '+919000000124',
              role: 'therapist',
            ),
          ],
        ),
        parentsProvider.overrideWith((ref) async {
          if (failParents) throw Exception('Unavailable');
          return [parent];
        }),
      ],
      child: MaterialApp(
        home: EnrollmentWizardScreen(
          existingChildId: legacyChild ? 'child-1' : null,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> fillIdentity(WidgetTester tester) async {
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Full Name *'),
    'Test Child',
  );
  await tester.tap(find.widgetWithText(TextFormField, 'Date of Birth *'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
  await tester.tap(
    find.widgetWithText(DropdownButtonFormField<String>, 'Gender *'),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Girl').last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'editing preserves legacy caregiver and consent values without dropdown crashes',
    (tester) async {
      await pumpWizard(tester, legacyChild: true);
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Aunt'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Aunt'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('a removed therapist does not crash a prefilled selector', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TherapistDropdown(
            therapists: const [],
            value: 'removed-therapist',
            onChanged: (_) {},
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Unassigned'), findsWidgets);
  });
  testWidgets(
    'all six enrollment steps validate and submit a calendar birthday',
    (tester) async {
      final enrollment = CapturingEnrollment();
      await pumpWizard(tester, enrollment: enrollment);
      await fillIdentity(tester);
      await tester.ensureVisible(
        find.widgetWithText(DropdownButtonFormField<String>, 'Parent *'),
      );
      await tester.tap(
        find.widgetWithText(DropdownButtonFormField<String>, 'Parent *'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Test Parent (+919000000123)').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Please select at least one diagnosis'), findsOneWidget);
      await tester.tap(find.text('ASD'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(
        find.widgetWithText(
          DropdownButtonFormField<String>,
          'Primary Caregiver *',
        ),
      );
      await tester.tap(
        find.widgetWithText(
          DropdownButtonFormField<String>,
          'Primary Caregiver *',
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mother').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speech & Language'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit Enrollment'));
      await tester.pumpAndSettle();
      expect(enrollment.payload, isNull);
      expect(
        find.text('Assign at least one therapist to a therapy focus area'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byType(TherapistDropdown));
      await tester.tap(find.byType(TherapistDropdown));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Test Therapist').last);
      await tester.pumpAndSettle();
      final day = find
          .descendant(
            of: find.byType(SchedulePicker),
            matching: find.byType(GestureDetector),
          )
          .first;
      await tester.ensureVisible(day);
      await tester.tap(day);
      await tester.pumpAndSettle();
      final mode = find.widgetWithText(
        DropdownButtonFormField<String>,
        'Enrollment Mode',
      );
      await tester.ensureVisible(mode);
      await tester.tap(mode);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Online').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Improve Speech'));
      await tester.tap(find.text('Improve Speech'));
      await tester.pumpAndSettle();
      final consent = find.widgetWithText(
        DropdownButtonFormField<String>,
        'Consent Given By *',
      );
      await tester.ensureVisible(consent);
      await tester.tap(consent);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mother').last);
      await tester.pumpAndSettle();
      final confirmation = find.byType(CheckboxListTile).first;
      await tester.ensureVisible(confirmation);
      await tester.tap(confirmation);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit Enrollment'));
      await tester.pumpAndSettle();
      expect(enrollment.payload?['dob'], '2018-01-01');
      expect(enrollment.payload?['gender'], 'girl');
      expect(enrollment.payload?['parent_id'], parent.id);
      expect(
        (enrollment.payload?['therapists'] as List).single['therapy_type'],
        'speech',
      );
      expect(
        (enrollment.payload?['therapists'] as List)
            .single['schedule'][0]['enrollment_mode'],
        'online',
      );
      expect(tester.takeException(), isNull);
    },
  );
  for (final width in [390.0, 1024.0]) {
    testWidgets('gender menu has readable text at $width pixels', (
      tester,
    ) async {
      await pumpWizard(tester, width: width);
      await tester.tap(
        find.widgetWithText(DropdownButtonFormField<String>, 'Gender *'),
      );
      await tester.pumpAndSettle();
      final paragraph = tester.renderObject<RenderParagraph>(
        find.text('Girl').last,
      );
      expect(paragraph.text.style?.color, isNotNull);
      expect(paragraph.text.style!.color!.computeLuminance(), lessThan(0.8));
      await tester.tap(find.text('Girl').last);
      await tester.pumpAndSettle();
      expect(find.text('Girl'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('correcting a required name clears its old error', (
    tester,
  ) async {
    await pumpWizard(tester);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Enter child name'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Full Name *'),
      'Test Child',
    );
    await tester.pumpAndSettle();
    expect(find.text('Enter child name'), findsNothing);
  });

  testWidgets('missing parent data blocks advancing and provides retry', (
    tester,
  ) async {
    await pumpWizard(tester, failParents: true);
    await fillIdentity(tester);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Step 1 of 6 — Child Information'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Step 2 of 6 — Family Background'), findsNothing);
  });

  testWidgets('required card selections participate in Form validation', (
    tester,
  ) async {
    final key = GlobalKey<FormState>();
    final selected = <String>{};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Form(
              key: key,
              child: SelectableCardGroup(
                options: const ['ASD'],
                selected: selected,
                validator: selected.isEmpty ? 'Choose a diagnosis' : null,
                onTap: (value) => setState(() => selected.add(value)),
              ),
            ),
          ),
        ),
      ),
    );
    expect(key.currentState!.validate(), isFalse);
    await tester.pump();
    await tester.tap(find.text('ASD'));
    await tester.pumpAndSettle();
    expect(key.currentState!.validate(), isTrue);
  });
}
