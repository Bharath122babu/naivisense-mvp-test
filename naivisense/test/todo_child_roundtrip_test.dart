import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/repositories/children_repository.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/features/center_head/providers/enrollment_provider.dart';
import 'package:naivisense/features/center_head/screens/enrollment_wizard_screen.dart';
import 'workflow_api_fixture.dart';

const parent = UserModel(
  id: 'parent',
  name: 'Parent',
  phone: '+919000000001',
  role: 'parent',
);
const clinician = UserModel(
  id: 't1',
  name: 'First clinician',
  phone: '+919000000002',
  role: 'therapist',
);
const second = UserModel(
  id: 't2',
  name: 'Second clinician',
  phone: '+919000000003',
  role: 'lead_therapist',
);
const firstRoutine = {
  'enrollment_mode': 'offline',
  'days': [1],
  'from_time': '09:00',
  'to_time': '10:00',
};
const extraRoutine = {
  'enrollment_mode': 'online',
  'days': [3],
  'from_time': '14:00',
  'to_time': '15:00',
};

class RoundtripChildren extends ChildrenRepository {
  RoundtripChildren(this.known) : super(ApiService());
  final bool known;
  @override
  Future<Map<String, dynamic>> getChildRaw(String id) async => {
    '_id': id,
    'name': 'Test child',
    'dob': '2019-01-01',
    'gender': 'boy',
    'severity': 'mild',
    'diagnosis': ['ASD'],
    'home_context': {'primary_caregiver': 'mother'},
    'goals': {
      'priorities': ['Improve Speech'],
    },
    'parent_id': 'parent',
    'updated_at': 'opaque-version',
    'consent_record': {'confirmed': true, 'given_by': 'Parent'},
    'medical': {
      'legacy_extension': {'preserve': true},
      if (known) ...{
        'seizures': true,
        'choking_risk': false,
        'behavioural_risk': false,
        'allergies': ['latex'],
      },
    },
    'therapists': [
      {
        'therapist_id': 't1',
        'therapy_type': 'speech',
        'schedule': [firstRoutine, extraRoutine],
      },
      {
        'therapist_id': 't2',
        'therapy_type': 'speech',
        'schedule': [extraRoutine],
      },
    ],
  };
}

class RoundtripEnrollment extends EnrollmentNotifier {
  Map<String, dynamic>? captured;
  @override
  Future<bool> update(String id, Map<String, dynamic> payload) async {
    captured = payload;
    return false;
  }
}

void main() {
  for (final scenario in [(false, false), (true, false), (false, true)]) {
    final (known, removePrimary) = scenario;
    testWidgets(
      'edit retains all clinicians/routines and safety unknown state ($known, remove primary: $removePrimary)',
      (tester) async {
        tester.view.physicalSize = const Size(390, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final enrollment = RoundtripEnrollment();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              apiServiceProvider.overrideWithValue(WorkflowApiFixture()),
              childrenRepositoryProvider.overrideWithValue(
                RoundtripChildren(known),
              ),
              enrollmentProvider.overrideWith(() => enrollment),
              parentsProvider.overrideWith((ref) async => [parent]),
              therapistsProvider.overrideWith(
                (ref) async => [clinician, second],
              ),
            ],
            child: const MaterialApp(
              home: EnrollmentWizardScreen(existingChildId: 'child'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (var step = 0; step < 5; step++) {
          await tester.tap(find.text('Next'));
          await tester.pumpAndSettle();
        }
        if (removePrimary) {
          final dropdown = find.descendant(
            of: find
                .byWidgetPredicate(
                  (w) => w.runtimeType.toString() == 'TherapistDropdown',
                )
                .first,
            matching: find.byType(DropdownButtonFormField<String>),
          );
          await tester.ensureVisible(dropdown);
          await tester.tap(dropdown);
          await tester.pumpAndSettle();
          await tester.tap(find.text('— Unassigned —').last);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('Save Changes'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(enrollment.captured, isNotNull);
        final rows = enrollment.captured!['therapists'] as List;
        expect(rows.length, removePrimary ? 1 : 2);
        expect(
          rows.first['schedule'],
          removePrimary ? [extraRoutine] : [firstRoutine, extraRoutine],
        );
        expect(rows.last['therapist_id'], 't2');
        final medical = enrollment.captured!['medical'] as Map;
        expect(medical['legacy_extension'], {'preserve': true});
        expect(medical.containsKey('seizures'), known);
        expect(medical.containsKey('allergies'), known);
        if (known) {
          expect(medical['seizures'], isTrue);
          expect(medical['allergies'], ['latex']);
        }
        expect(enrollment.captured!['expected_edit_version'], 'opaque-version');
      },
    );
  }
}
