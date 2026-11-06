import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/diet_plan.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/dietician/providers/dietician_provider.dart';
import 'package:naivisense/features/dietician/screens/dietician_child_profile_screen.dart';
import 'package:naivisense/features/parent/widget/diet_plan_section.dart';
import 'package:naivisense/features/parent/widget/home_plan.dart';
import 'package:naivisense/shared/widgets/app_top_bar.dart';
import 'package:naivisense/shared/widgets/skeleton_widgets.dart';
import 'package:naivisense/shared/widgets/state_widgets.dart' as sw;

Widget _wrap(Widget child, {List<Override> overrides = const []}) {
  return ProviderScope(
    overrides: [
      authProvider.overrideWith(
        (ref) => _MockAuthNotifier(
          const AuthState(
            status: AuthStatus.authenticated,
            user: UserModel(
              id: 'usr_test',
              name: 'Dr. Clinical Tester',
              phone: '+919655817124',
              role: 'dietician',
            ),
          ),
        ),
      ),
      ...overrides,
    ],
    child: MaterialApp(
      theme: ThemeData(fontFamily: 'Inter'),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

class _MockAuthNotifier extends StateNotifier<AsyncValue<AuthState>>
    implements AuthNotifier {
  _MockAuthNotifier(AuthState initial) : super(AsyncData(initial));

  @override
  Future<void> logout() async {
    state = const AsyncData(AuthState(status: AuthStatus.unauthenticated));
  }

  @override
  Future<void> logoutEverywhere() async {
    state = const AsyncData(AuthState(status: AuthStatus.unauthenticated));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Phase 07 - Clinical Home Plan & Diet Plan', () {
    testWidgets('HomePlanSection renders skeleton during loading and empty state when null', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const HomePlanSection(plan: AsyncLoading()),
        ),
      );

      expect(find.byType(ClinicalSectionSkeleton), findsOneWidget);
      expect(find.text('Home Care Plan'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const HomePlanSection(plan: AsyncData(null)),
        ),
      );

      expect(find.byType(sw.AppEmptyState), findsOneWidget);
      expect(find.text('No Active Care Plan'), findsOneWidget);
    });

    testWidgets('DietPlanSection renders skeleton during loading and empty state when null', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const DietPlanSection(dietPlan: AsyncLoading()),
        ),
      );

      expect(find.byType(ClinicalSectionSkeleton), findsOneWidget);
      expect(find.text('Diet Plan'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const DietPlanSection(dietPlan: AsyncData(null)),
        ),
      );

      expect(find.byType(sw.AppEmptyState), findsOneWidget);
    });
  });

  group('Phase 07 - Dietician Child Profile Screen', () {
    testWidgets('DieticianChildProfileScreen renders AppTopBar and Create New Diet Chart button', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const DieticianChildProfileScreen(childId: 'c_123'),
          overrides: [
            dieticianChildDietPlanProvider('c_123').overrideWith((ref) => Stream.value(null)),
          ],
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Child Diet Profile'), findsOneWidget);
      expect(find.text('Manage meals, dietary restrictions, and clinical charts'), findsOneWidget);
      expect(find.text('Create New Diet Chart'), findsOneWidget);
      expect(find.byType(AppTopBar), findsOneWidget);
    });
  });
}
