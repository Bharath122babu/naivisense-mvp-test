// Coverage for the redesigned Centre Head "Therapist Management" section:
// `TherapistsSection` (search added this turn — client-side over the
// already-fetched `GET /users/therapists-overview` list, no new endpoint,
// no status filter since therapists carry no status field) and
// `TherapistAdminCard` (restyled to the same compact card language as
// Children Management's `ChildAdminCard` — bordered surface, no stacked
// Dividers, assigned-children moved into a tinted sub-panel). Same
// fields, same expand/collapse interaction for the children list — no
// detail screen exists, so none was invented; the card's own
// expand/collapse remains the "see everything" affordance.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/therapist_overview.dart';
import 'package:naivisense/features/center_head/widgets/therapist_admin_card.dart';
import 'package:naivisense/features/center_head/widgets/therapists_section.dart';

TherapistOverview _therapist({
  required String id,
  required String name,
  String qualification = 'MSc Speech Pathology',
  List<String> specialties = const ['Speech Therapy'],
  int yearsExperience = 5,
  List<TherapistChildSummary> children = const [],
  double? rating,
  int ratingCount = 0,
}) {
  return TherapistOverview(
    id: id,
    name: name,
    phone: '98765 43210',
    specialties: specialties,
    therapyMethods: specialties,
    qualification: qualification,
    yearsExperience: yearsExperience,
    children: children,
    sessionRatingAverage: rating,
    sessionRatingCount: ratingCount,
  );
}

final _therapists = [
  _therapist(
    id: 't1',
    name: 'Dr. Nair',
    qualification: 'MSc Speech Pathology',
    specialties: const ['Speech Therapy', 'ABA'],
    yearsExperience: 8,
    children: const [
      TherapistChildSummary(id: 'c1', name: 'Aarav Sharma', diagnosis: ['Speech Delay'], severity: 'moderate', therapyType: 'Speech Therapy'),
      TherapistChildSummary(id: 'c2', name: 'Ishaan Sharma', diagnosis: ['Speech Delay'], severity: 'mild', therapyType: 'Speech Therapy'),
      TherapistChildSummary(id: 'c3', name: 'Rohan Das', diagnosis: ['ASD'], severity: 'severe', therapyType: 'Speech Therapy'),
    ],
  ),
  _therapist(id: 't2', name: 'Ms. Rao', qualification: 'BOT (Occupational Therapy)', specialties: const ['Occupational Therapy']),
  _therapist(id: 't3', name: 'Mr. Iyer', qualification: 'MPhil Behavioral Science', specialties: const ['Behavioral Therapy']),
];

final _twoChildrenTherapist = _therapist(
  id: 't4',
  name: 'Dr. Verma',
  children: const [
    TherapistChildSummary(id: 'c4', name: 'Kabir Singh', diagnosis: ['ADHD'], severity: 'moderate', therapyType: 'Speech Therapy'),
    TherapistChildSummary(id: 'c5', name: 'Diya Patel', diagnosis: ['ASD'], severity: 'mild', therapyType: 'Speech Therapy'),
  ],
);

final _zeroChildrenTherapist = _therapist(id: 't5', name: 'Dr. Kapoor');

final _moreThanTwoChildrenTherapist = _therapist(
  id: 't6',
  name: 'Dr. Bhatia',
  children: const [
    TherapistChildSummary(id: 'c6', name: 'Kabir Singh', diagnosis: ['ADHD'], severity: 'moderate', therapyType: 'Speech Therapy'),
    TherapistChildSummary(id: 'c7', name: 'Diya Patel', diagnosis: ['ASD'], severity: 'mild', therapyType: 'Speech Therapy'),
    TherapistChildSummary(id: 'c8', name: 'Zoya Khan', diagnosis: ['Speech Delay'], severity: 'severe', therapyType: 'Speech Therapy'),
  ],
);

Future<void> _pumpAt(
  WidgetTester tester,
  double width,
  AsyncValue<List<TherapistOverview>> therapists,
) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: TherapistsSection(therapists: therapists)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test(
    'Therapist rating JSON supports fractional averages and older responses',
    () {
      final rated = TherapistOverview.fromJson({
        'session_rating_average': 4.25,
        'session_rating_count': 21,
      });
      expect(rated.sessionRatingAverage, 4.25);
      expect(rated.sessionRatingCount, 21);
      final unrated = TherapistOverview.fromJson({});
      expect(unrated.sessionRatingAverage, isNull);
      expect(unrated.sessionRatingCount, 0);
    },
  );

  testWidgets(
    'Card shows parent rating and count, with an honest unrated state',
    (tester) async {
      await _pumpAt(
        tester,
        539,
        AsyncValue.data([
          _therapist(
            id: 'rated',
            name: 'Rated therapist',
            rating: 4.25,
            ratingCount: 21,
          ),
          _therapist(id: 'unrated', name: 'New therapist'),
        ]),
      );
      expect(find.text('4.3 · 21 reviews'), findsOneWidget);
      expect(find.text('Not yet rated'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Rating fits a narrow screen with enlarged text', (tester) async {
    tester.view.physicalSize = const Size(320, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 1400),
            textScaler: TextScaler.linear(2),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: TherapistAdminCard(
                  compact: true,
                  therapist: _therapist(
                    id: 'rated',
                    name: 'Rated therapist',
                    rating: 4.5,
                    ratingCount: 125,
                    qualification:
                        'MSc Clinical Psychology with ABA certification',
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('4.5 · 125 reviews'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets(
      'TherapistsSection renders without error at ${width.toInt()}px',
      (tester) async {
        await _pumpAt(tester, width, AsyncValue.data(_therapists));
        expect(tester.takeException(), isNull);
        expect(find.text('Dr. Nair'), findsOneWidget);
      },
    );
  }

  testWidgets('Mobile renders a single-column grid', (tester) async {
    await _pumpAt(tester, 390, AsyncValue.data(_therapists));
    expect(tester.takeException(), isNull);
    final grid = tester.widget<SliverMasonryGrid>(
      find.byType(SliverMasonryGrid),
    );
    final delegate = grid.gridDelegate as SliverSimpleGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 1);

    // Mobile is always 1 column here (no row-neighbor to align height
    // with), so cards should skip their row-alignment placeholder rows.
    final cards = tester.widgetList<TherapistAdminCard>(find.byType(TherapistAdminCard));
    expect(cards.every((c) => c.compact), isTrue);
  });

  testWidgets('Tablet renders a 2-column grid', (tester) async {
    await _pumpAt(tester, 768, AsyncValue.data(_therapists));
    expect(tester.takeException(), isNull);
    final grid = tester.widget<SliverMasonryGrid>(
      find.byType(SliverMasonryGrid),
    );
    final delegate = grid.gridDelegate as SliverSimpleGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 2);
  });

  testWidgets('Desktop renders a 3-column grid', (tester) async {
    await _pumpAt(tester, 1280, AsyncValue.data(_therapists));
    expect(tester.takeException(), isNull);
    final grid = tester.widget<SliverMasonryGrid>(
      find.byType(SliverMasonryGrid),
    );
    final delegate = grid.gridDelegate as SliverSimpleGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 3);
  });

  testWidgets('Shows the therapist count summary line', (tester) async {
    await _pumpAt(tester, 390, AsyncValue.data(_therapists));
    expect(tester.takeException(), isNull);
    expect(find.text('3 therapists at your centre'), findsOneWidget);
  });

  testWidgets('Search filters by therapist name (client-side, no new fetch)', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_therapists));
    await tester.enterText(find.byType(TextField), 'Nair');
    await tester.pumpAndSettle();

    expect(find.text('Dr. Nair'), findsOneWidget);
    expect(find.text('Ms. Rao'), findsNothing);
    expect(find.text('Mr. Iyer'), findsNothing);
  });

  testWidgets('Search also matches on specialty', (tester) async {
    await _pumpAt(tester, 390, AsyncValue.data(_therapists));
    await tester.enterText(find.byType(TextField), 'Occupational');
    await tester.pumpAndSettle();

    expect(find.text('Ms. Rao'), findsOneWidget);
    expect(find.text('Dr. Nair'), findsNothing);
  });

  testWidgets('No-match search shows a clean empty state, not an error', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_therapists));
    await tester.enterText(find.byType(TextField), 'Nonexistent Therapist');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('No therapists match "Nonexistent Therapist"'), findsOneWidget);
  });

  testWidgets('Shows a clean empty state when there are no therapists at all', (
    tester,
  ) async {
    await _pumpAt(tester, 390, const AsyncValue.data([]));
    expect(tester.takeException(), isNull);
    expect(find.text('No therapists registered yet'), findsOneWidget);
  });

  testWidgets('Shows an error state on failure', (tester) async {
    await _pumpAt(tester, 390, AsyncValue.error('network error', StackTrace.empty));
    expect(tester.takeException(), isNull);
    expect(find.text('Something went wrong. Please try again or contact support.'), findsOneWidget);
    expect(find.text('network error'), findsNothing);
  });

  // -- TherapistAdminCard field coverage -----------------------------------

  testWidgets('Card shows name, phone, experience, qualification, specialties', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_therapists));
    expect(tester.takeException(), isNull);

    expect(find.text('Dr. Nair'), findsOneWidget);
    expect(find.text('98765 43210'), findsWidgets);
    expect(find.text('8 yrs'), findsOneWidget);
    expect(find.text('MSc Speech Pathology'), findsOneWidget);
    expect(find.text('Speech Therapy'), findsWidgets);
    expect(find.text('ABA'), findsOneWidget);
  });

  testWidgets('A therapist with no assigned children shows the fallback line', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_therapists));
    expect(tester.takeException(), isNull);
    expect(find.text('No assigned children'), findsNWidgets(2)); // Rao + Iyer
  });

  testWidgets('Shows only the first 2 children, with a "+N more" expand toggle', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_therapists));
    expect(tester.takeException(), isNull);

    expect(find.text('Aarav Sharma'), findsOneWidget);
    expect(find.text('Ishaan Sharma'), findsOneWidget);
    expect(find.text('Rohan Das'), findsNothing);
    expect(find.text('+1 more'), findsOneWidget);

    await tester.tap(find.text('+1 more'));
    await tester.pumpAndSettle();

    expect(find.text('Rohan Das'), findsOneWidget);
    expect(find.text('Show less'), findsOneWidget);
  });

  testWidgets('Each assigned child shows its own severity badge', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_therapists));
    expect(tester.takeException(), isNull);
    expect(find.text('Moderate'), findsOneWidget);
    expect(find.text('Mild'), findsOneWidget);
  });

  testWidgets('A therapist with many specialties and a full caseload does not overflow at any width', (
    tester,
  ) async {
    final dense = [
      _therapist(
        id: 't9',
        name: 'Dr. Extremely Long Professional Name',
        qualification: 'PhD Clinical Psychology, MSc Applied Behaviour Analysis',
        specialties: const [
          'Speech Therapy',
          'Occupational Therapy',
          'ABA',
          'Special Education',
          'Physical Therapy',
        ],
        yearsExperience: 15,
        children: List.generate(
          5,
          (i) => TherapistChildSummary(
            id: 'c$i',
            name: 'Child Number $i',
            diagnosis: const ['Speech Delay', 'ASD'],
            severity: i.isEven ? 'severe' : 'mild',
            therapyType: 'Speech Therapy',
          ),
        ),
      ),
    ];
    for (final width in [390.0, 768.0, 1280.0]) {
      await _pumpAt(tester, width, AsyncValue.data(dense));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'A therapist with zero specialties on file renders the same card height as one with some',
    (tester) async {
      final withoutSpecialties = _therapist(id: 't7', name: 'Dr. Menon', specialties: const []);
      final withSpecialties = _therapist(id: 't8', name: 'Dr. Ahluwalia', specialties: const ['Speech Therapy']);

      await _pumpAt(tester, 1280, AsyncValue.data([withoutSpecialties, withSpecialties]));
      expect(tester.takeException(), isNull);

      final cards = find.byType(TherapistAdminCard);
      expect(cards, findsNWidgets(2));

      final heightWithout = tester.getSize(cards.at(0)).height;
      final heightWith = tester.getSize(cards.at(1)).height;
      expect(heightWithout, closeTo(heightWith, 1.0));
    },
  );

  testWidgets('Mobile: a therapist with no specialties shows no placeholder chip at all', (
    tester,
  ) async {
    // Mobile (`compact`) is always alone in its own row — no neighbor to
    // align height with — so the placeholder is skipped entirely rather
    // than reserved-but-invisible.
    final noSpecialties = _therapist(id: 't9', name: 'Dr. Kapoor', specialties: const []);
    await _pumpAt(tester, 390, AsyncValue.data([noSpecialties]));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('specialties-visibility')), findsNothing);
  });

  testWidgets('Tablet: a therapist with no specialties still reserves the placeholder chip', (
    tester,
  ) async {
    // Non-mobile keeps the row-alignment placeholder — real neighbors
    // exist in the same masonry-grid row there.
    final noSpecialties = _therapist(id: 't9', name: 'Dr. Kapoor', specialties: const []);
    await _pumpAt(tester, 768, AsyncValue.data([noSpecialties]));
    expect(tester.takeException(), isNull);
    final visibility = tester.widget<Visibility>(find.byKey(const Key('specialties-visibility')));
    expect(visibility.visible, isFalse);
  });

  testWidgets(
    'Cards with 0, exactly 2, and more than 2 children all render the same collapsed height',
    (tester) async {
      await _pumpAt(
        tester,
        1280,
        AsyncValue.data([_zeroChildrenTherapist, _twoChildrenTherapist, _moreThanTwoChildrenTherapist]),
      );
      expect(tester.takeException(), isNull);

      final cards = find.byType(TherapistAdminCard);
      expect(cards, findsNWidgets(3));

      final heightWithZero = tester.getSize(cards.at(0)).height;
      final heightWithTwo = tester.getSize(cards.at(1)).height;
      final heightWithMore = tester.getSize(cards.at(2)).height;
      // A 1px tolerance for text-layout rounding between independently
      // laid-out `Text` widgets — not a real visual gap. The >2 case's
      // "+N more" link now occupies the same reserved height the other
      // two only fill with an invisible placeholder.
      expect(heightWithZero, closeTo(heightWithTwo, 1.0));
      expect(heightWithMore, closeTo(heightWithTwo, 1.0));
    },
  );
}
