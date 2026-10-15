import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/concern.dart';
import 'package:naivisense/data/models/review.dart';
import 'package:naivisense/features/lead_therapist/providers/lead_therapist_provider.dart';
import 'package:naivisense/features/lead_therapist/screens/lead_therapist_home_screen.dart';
import 'package:naivisense/features/parent/widget/published_reviews_section.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';

const child = ChildModel(
  id: 'child',
  name: 'Synthetic Child',
  ageYears: 5,
  diagnosis: [],
  severity: 'mild',
  centerId: 'centre',
  therapists: [],
  parentId: 'parent',
);

class LoggedOut extends AuthNotifier {
  @override
  Future<AuthState> build() async =>
      const AuthState(status: AuthStatus.unauthenticated);
}

void main() {
  for (final width in [390.0, 768.0]) {
    testWidgets('lead can reach fourth concern at $width', (tester) async {
      tester.view.physicalSize = Size(width, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(LoggedOut.new),
            ltChildrenProvider.overrideWith((_) async => [child]),
            ltAllOpenConcernsProvider.overrideWith(
              (_, id) async => List.generate(
                4,
                (i) => ConcernModel(
                  id: 'concern-$i',
                  childId: id,
                  createdBy: 'psychologist',
                  createdByRole: 'clinical_psychologist',
                  category: 'behavior',
                  description: 'Concern number $i',
                  status: 'open',
                  createdAt: DateTime(2026, 10, 6),
                ),
              ),
            ),
          ],
          child: const MaterialApp(home: LeadTherapistHomeScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Concern number 3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('lead concerns failure is visible and retryable', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(LoggedOut.new),
          ltChildrenProvider.overrideWith((_) async => [child]),
          ltAllOpenConcernsProvider.overrideWith((_, id) async {
            calls++;
            throw Exception('Offline');
          }),
        ],
        child: const MaterialApp(home: LeadTherapistHomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Could not load concerns for Synthetic Child'),
      findsOneWidget,
    );
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(calls, 2);
  });
  testWidgets(
    'parents can read the fourth published review and full observations',
    (tester) async {
      final reviews = List.generate(
        4,
        (i) => ReviewModel(
          id: '$i',
          childId: 'child',
          reviewType: 'monthly',
          createdBy: 'therapist',
          periodStart: DateTime(2026, 10, 1),
          periodEnd: DateTime(2026, 10, 6),
          textObservations: 'Review $i observations',
          videoIds: [],
          status: 'published',
          createdAt: DateTime(2026, 10, 6),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PublishedReviewsSection(reviews: AsyncData(reviews)),
            ),
          ),
        ),
      );
      expect(find.text('Review 3 observations'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('Review 3 observations')).maxLines,
        isNull,
      );
    },
  );
}
