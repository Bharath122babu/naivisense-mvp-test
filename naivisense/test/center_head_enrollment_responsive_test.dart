// Coverage for the Centre Head Enrollment Wizards' responsive redesign
// (Therapist 5-step, Parent 1-step, Child 6-step) — bordered section
// cards, tablet/desktop 2-column field pairing via the new shared
// `TwoColumnRow`/`EnrollmentSectionCard` widgets, and the confirmed
// real password-length validator fix (was "< 6", backend requires
// min(8) — `EnrollTherapistSchema`/`EnrollParentSchema`). No submission
// payload, provider, or backend file is touched by this task; these
// tests exercise the real screens against fake notifiers/providers, no
// network.
//
// Therapist went from 4 to 5 steps in a later pass: `EnrollTherapistSchema`
// required `available_slots` (min 1) that the wizard never collected at
// all — see step4_availability.dart's own doc comment. That pass's tests
// are below, in their own group.
//
// A `mail_credentials` field/step briefly existed too (a "Mail Setup"
// step 5 of 6), also added to satisfy the schema — then removed again,
// backend and frontend both, once tracing mail.service.ts confirmed
// nothing ever read it. Real SMTP is set up once per Centre at Centre
// Head enrollment time (CenterProfileModel.smtp_credentials), not per
// therapist.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/features/center_head/providers/enrollment_provider.dart';
import 'package:naivisense/features/center_head/providers/parent_enrollment_provider.dart';
import 'package:naivisense/features/center_head/providers/therapist_enrollment_provider.dart';
import 'package:naivisense/features/center_head/screens/enrollment_wizard_screen.dart';
import 'package:naivisense/features/center_head/screens/parent_enrollment_screen.dart';
import 'package:naivisense/features/center_head/screens/therapist_enrollment_wizard_screen.dart';
import 'package:naivisense/features/center_head/widgets/step1.dart';
import 'package:naivisense/features/center_head/widgets/step6_documents.dart';
import 'package:naivisense/features/center_head/widgets/two_column_row.dart';

// -- Fake notifiers (mirrors the pattern already established in
// center_head_profile_test.dart / center_head_payments_test.dart) ---------

class _FakeParentEnrollmentNotifier extends ParentEnrollmentNotifier {
  Map<String, dynamic>? lastPayload;

  @override
  Future<bool> submit(Map<String, dynamic> data) async {
    lastPayload = data;
    state = state.copyWith(loading: false, success: true);
    return true;
  }
}

class _FakeTherapistEnrollmentNotifier extends TherapistEnrollmentNotifier {
  void setSaving(bool value) => state = state.copyWith(loading: value);

  Map<String, dynamic>? lastPayload;

  @override
  Future<bool> submit({
    required Map<String, dynamic> data,
    dynamic profilePhoto,
    dynamic degreeCert,
    dynamic identityProof,
  }) async {
    lastPayload = data;
    state = state.copyWith(loading: false, success: true);
    return true;
  }
}

Future<void> _pumpAt(
  WidgetTester tester,
  double width,
  Widget child, {
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = Size(width, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(home: child),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _fillThroughSpecialization(WidgetTester tester) async {
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Full Name *'),
    'Dr. Nair',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Phone Number *'),
    '9876543210',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Initial password *'),
    'synthetic-initial-123',
  );
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();

  await tester.enterText(
    find.widgetWithText(TextFormField, 'Highest Degree / Qualification *'),
    'M.Sc SLP',
  );
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();

  await tester.tap(find.text('Speech Therapy'));
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();
  await tester.tap(find.text("Add a time slot"));
  await tester.pumpAndSettle();
}

void main() {
  // -- TwoColumnRow ---------------------------------------------------------

  group('TwoColumnRow', () {
    testWidgets('Stacks vertically on mobile', (tester) async {
      await _pumpAt(
        tester,
        390,
        const Scaffold(
          body: TwoColumnRow(left: Text('Left'), right: Text('Right')),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(Column), findsWidgets);
      expect(find.text('Left'), findsOneWidget);
      expect(find.text('Right'), findsOneWidget);
    });

    testWidgets('Places fields side by side on tablet/desktop', (tester) async {
      await _pumpAt(
        tester,
        1280,
        const Scaffold(
          body: TwoColumnRow(left: Text('Left'), right: Text('Right')),
        ),
      );
      expect(tester.takeException(), isNull);
      final row = tester.widget<Row>(find.byType(Row));
      // Expanded(left), gap, Expanded(right)
      expect(row.children.whereType<Expanded>().length, 2);
    });
  });

  // -- Therapist Step 1: password validator fix ------------------------------

  group('TherapistStep1', () {
    Future<void> pumpStep1(WidgetTester tester) async {
      final nameCtrl = TextEditingController();
      final phoneCtrl = TextEditingController();
      final emailCtrl = TextEditingController();
      final formKey = GlobalKey<FormState>();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: TherapistStep1(
                  nameController: nameCtrl,
                  phoneController: phoneCtrl,
                  onPhoneChanged: (_) {},
                  emailController: emailCtrl,
                  passwordController: TextEditingController(),
                  dob: null,
                  onDobChanged: (_) {},
                  gender: 'male',
                  genderOptions: const ['male', 'female', 'other'],
                  onGenderChanged: (_) {},
                  ageYears: (d) => 0,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      formKey.currentState!.validate();
      await tester.pump();
    }

    testWidgets('Enrollment requires a centre-head-set initial password', (
      tester,
    ) async {
      await pumpStep1(tester);
      expect(
        find.widgetWithText(TextFormField, 'Initial password *'),
        findsOneWidget,
      );
      expect(find.text('Use 12–128 characters'), findsOneWidget);
      expect(
        find.textContaining('clinician chooses their own password'),
        findsNothing,
      );
    });

    testWidgets('Shows the "Personal Details" section card', (tester) async {
      await _pumpAt(
        tester,
        390,
        Scaffold(
          body: SingleChildScrollView(
            child: TherapistStep1(
              nameController: TextEditingController(),
              phoneController: TextEditingController(),
              onPhoneChanged: (_) {},
              emailController: TextEditingController(),
              passwordController: TextEditingController(),
              dob: null,
              onDobChanged: (_) {},
              gender: 'male',
              genderOptions: const ['male', 'female', 'other'],
              onGenderChanged: (_) {},
              ageYears: (d) => 0,
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Personal Details'), findsOneWidget);
    });
  });

  // -- Therapist full wizard --------------------------------------------------

  group('TherapistEnrollmentWizardScreen', () {
    testWidgets('name and optional email errors stay on the identity step', (
      tester,
    ) async {
      await _pumpAt(tester, 390, const TherapistEnrollmentWizardScreen());
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Full Name *'),
        'A',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Phone Number *'),
        '9876543210',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email (optional)'),
        'invalid-email',
      );
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Enter at least 2 characters'), findsOneWidget);
      expect(find.text('Enter a valid email address'), findsOneWidget);
      expect(find.text('Personal Details'), findsOneWidget);
    });

    for (final width in [390.0, 768.0, 1280.0]) {
      testWidgets('Renders without overflow at ${width.toInt()}px', (
        tester,
      ) async {
        await _pumpAt(tester, width, const TherapistEnrollmentWizardScreen());
        expect(tester.takeException(), isNull);
        expect(find.text('Personal Details'), findsOneWidget);
      });
    }

    testWidgets(
      'Filling required Step 1 fields and tapping Next advances to Step 2',
      (tester) async {
        await _pumpAt(tester, 390, const TherapistEnrollmentWizardScreen());

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Full Name *'),
          'Dr. Nair',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Phone Number *'),
          '9876543210',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Initial password *'),
          'synthetic-initial-123',
        );

        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Professional Details'), findsOneWidget);
        // 5 steps now — Availability split out as its own step (with the
        // required available_slots field) — see step4_availability.dart.
        expect(find.textContaining('Step 2 of 5'), findsOneWidget);
      },
    );
  });

  // -- Therapist wizard: Availability step -------------------------------------

  group('TherapistEnrollmentWizardScreen — Availability', () {
    for (final width in [390.0, 768.0, 1280.0]) {
      testWidgets(
        'Navigating all 5 steps renders without overflow at ${width.toInt()}px',
        (tester) async {
          final fake = _FakeTherapistEnrollmentNotifier();
          await _pumpAt(tester, width, const TherapistEnrollmentWizardScreen(),
            overrides: [therapistEnrollmentProvider.overrideWith(() => fake)],
          );

          await _fillThroughSpecialization(tester);
          expect(tester.takeException(), isNull);
          expect(find.text('Weekly Availability'), findsOneWidget);

          // Availability: the seeded default slot is enough to advance.
          await tester.tap(find.text('Next'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Documents'), findsOneWidget);
          final documents = tester.widget<Step6Documents>(find.byType(Step6Documents));
          expect(documents.onProfileRemove, isNotNull);
          expect(documents.onDegreeRemove, isNotNull);
          expect(documents.onIdentityRemove, isNotNull);
          expect(documents.enabled, isTrue);
          fake.setSaving(true);
          await tester.pump();
          expect(tester.widget<Step6Documents>(find.byType(Step6Documents)).enabled, isFalse);
          fake.setSaving(false);
          await tester.pump();
        },
      );
    }

    testWidgets('Adding and removing a time slot updates the list', (
      tester,
    ) async {
      await _pumpAt(tester, 390, const TherapistEnrollmentWizardScreen());
      await _fillThroughSpecialization(tester);

      expect(find.text('MON'), findsOneWidget); // the seeded default slot
      expect(
        find.byTooltip('Remove slot'),
        findsOneWidget,
      ); // even the final slot can be explicitly removed

      await tester.tap(find.text('Add a time slot'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Remove slot'), findsNWidgets(2));

      await tester.tap(find.byTooltip('Remove slot').first);
      await tester.pumpAndSettle();
      expect(
        find.byTooltip('Remove slot'),
        findsOneWidget,
      ); // one explicit remaining slot
    });

    testWidgets(
      'Submitting the full wizard sends available_slots, not mail_credentials',
      (tester) async {
        final fake = _FakeTherapistEnrollmentNotifier();
        await _pumpAt(
          tester,
          390,
          const TherapistEnrollmentWizardScreen(),
          overrides: [therapistEnrollmentProvider.overrideWith(() => fake)],
        );

        await _fillThroughSpecialization(tester);
        await tester.tap(find.text('Add a time slot'));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(PopupMenuButton<int>).last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sunday').last);
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byType(DropdownButtonFormField<String>).last,
        );
        await tester.tap(find.byType(DropdownButtonFormField<String>).last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Online / Google Meet').last);
        await tester.pumpAndSettle();

        await tester.tap(
          find.text('Next'),
        ); // Availability: keep the seeded default slot
        await tester.pumpAndSettle();

        await tester.tap(find.text('Enroll Therapist'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(fake.lastPayload?['available_slots'], [
          {'day': 1, 'from_time': '09:00', 'to_time': '17:00'},
          {
            'day': 0,
            'mode': 'online',
            'from_time': '09:00',
            'to_time': '17:00',
          },
        ]);
        expect(fake.lastPayload?['password'], 'synthetic-initial-123');
        expect(fake.lastPayload?['available_days'], [0, 1]);
        expect(fake.lastPayload?['session_modes'], ['offline', 'online']);
        expect(fake.lastPayload?.containsKey('mail_credentials'), isFalse);
      },
    );
  });

  // -- Parent enrollment --------------------------------------------------------

  group('ParentEnrollmentScreen', () {
    for (final width in [390.0, 768.0, 1280.0]) {
      testWidgets('Renders without overflow at ${width.toInt()}px', (
        tester,
      ) async {
        await _pumpAt(tester, width, const ParentEnrollmentScreen());
        expect(tester.takeException(), isNull);
        // One full-width section card (name/phone/email/password paired
        // via `TwoColumnRow`) — matches the Therapist/Child wizards'
        // single-card-per-step shape, not the old two-cards-side-by-side
        // layout (`Parent Details` + `Contact Details`) that squeezed
        // each card to roughly half the already-narrow form width.
        expect(find.text('Parent Details'), findsOneWidget);
      });
    }

    testWidgets(
      'Parent enrollment asks the member to choose their own password',
      (tester) async {
        await _pumpAt(tester, 390, const ParentEnrollmentScreen());
        expect(
          find.textContaining('parent chooses their own password'),
          findsOneWidget,
        );
        expect(find.byType(TextFormField), findsNWidgets(3));
      },
    );

    testWidgets(
      'A valid submission calls the notifier with the correct payload',
      (tester) async {
        final fake = _FakeParentEnrollmentNotifier();
        await _pumpAt(
          tester,
          390,
          const ParentEnrollmentScreen(),
          overrides: [parentEnrollmentProvider.overrideWith(() => fake)],
        );

        await tester.enterText(
          find.byType(TextFormField).first,
          'Priya Sharma',
        );
        // Fields in the DOM order: Name, Phone, Email, Password.
        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(1), '9876543210');

        await tester.tap(find.text('Register Parent'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(fake.lastPayload?['name'], 'Priya Sharma');
        // IntlPhoneField (same widget Login uses) prefixes the selected
        // country's dial code — matches how phone numbers are actually
        // stored (and how Login itself submits them).
        expect(fake.lastPayload?['phone'], '+919876543210');
        expect(fake.lastPayload?.containsKey('password'), isFalse);
        expect(fake.lastPayload?.containsKey('email'), isFalse);
      },
    );
  });

  // -- Child enrollment wizard ---------------------------------------------------

  group('EnrollmentWizardScreen (Child)', () {
    List<Override> overrides() => [
      parentsProvider.overrideWith((ref) async => <UserModel>[]),
    ];

    for (final width in [390.0, 768.0, 1280.0]) {
      testWidgets('Renders without overflow at ${width.toInt()}px', (
        tester,
      ) async {
        await _pumpAt(
          tester,
          width,
          const EnrollmentWizardScreen(),
          overrides: overrides(),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Child Information'), findsOneWidget);
      });
    }

    testWidgets(
      'Desktop shows one Child Information card (identity fields + parent selection)',
      (tester) async {
        // Was previously two side-by-side cards ("Child Information" /
        // "Parent") on desktop, each squeezed to roughly half the wizard's
        // own width — now always one full-width card, matching every other
        // step in this wizard and giving each field real room. See
        // enrollment_wizard_screen.dart's own doc comment on this.
        await _pumpAt(
          tester,
          1280,
          const EnrollmentWizardScreen(),
          overrides: overrides(),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Child Information'), findsOneWidget);
        expect(find.text('Parent *'), findsOneWidget);
      },
    );
  });
}
