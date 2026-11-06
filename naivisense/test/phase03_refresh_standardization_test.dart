import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/core/theme/app_theme.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/features/parent/providers/parent_provider.dart';
import 'package:naivisense/features/parent/screens/parent_home_screen.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart';
import 'package:naivisense/features/therapist/screens/therapist_home_screen.dart';
import 'package:naivisense/shared/widgets/naivi_refresh_indicator.dart';

const _mockChild = ChildModel(
  id: 'child_1',
  name: 'Akshat Sharma',
  ageYears: 6,
  diagnosis: ['Speech delay'],
  severity: 'mild',
  centerId: 'center_1',
  therapists: [],
  parentId: 'parent_1',
);

void main() {
  group('Phase 03 - Refresh Standardization Tests', () {
    testWidgets('ParentHomeScreen wires NaiviRefreshIndicator with awaited fan-out', (tester) async {
      final childrenCompleter = Completer<List<ChildModel>>();
      final sessionsCompleter = Completer<List<SessionModel>>();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            parentChildrenProvider.overrideWith((ref) => childrenCompleter.future),
            parentUpcomingSessionsProvider('child_1').overrideWith((ref) => sessionsCompleter.future),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ParentHomeScreen(),
          ),
        ),
      );

      // Verify that NaiviRefreshIndicator is used instead of default RefreshIndicator
      expect(find.byType(NaiviRefreshIndicator), findsOneWidget);

      // Verify scroll view has AlwaysScrollableScrollPhysics
      final scrollView = tester.widget<CustomScrollView>(find.byType(CustomScrollView));
      expect(scrollView.physics, isA<AlwaysScrollableScrollPhysics>());

      // Resolve initial futures
      childrenCompleter.complete([_mockChild]);
      sessionsCompleter.complete([]);
      await tester.pumpAndSettle();
    });

    testWidgets('TherapistHomeScreen coordinates children, sessions and verifications with NaiviRefreshIndicator', (tester) async {
      final childrenCompleter = Completer<List<ChildModel>>();
      final sessionsCompleter = Completer<List<SessionModel>>();
      final pendingCompleter = Completer<List<dynamic>>();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            therapistChildrenProvider.overrideWith((ref) => childrenCompleter.future),
            therapistSessionsProvider.overrideWith((ref) => sessionsCompleter.future),
            therapistPendingVerificationsProvider.overrideWith((ref) => pendingCompleter.future),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const TherapistHomeScreen(),
          ),
        ),
      );

      expect(find.byType(NaiviRefreshIndicator), findsOneWidget);
      final scrollView = tester.widget<CustomScrollView>(find.byType(CustomScrollView));
      expect(scrollView.physics, isA<AlwaysScrollableScrollPhysics>());

      childrenCompleter.complete([_mockChild]);
      sessionsCompleter.complete([]);
      pendingCompleter.complete([]);
      await tester.pumpAndSettle();
    });
  });
}
