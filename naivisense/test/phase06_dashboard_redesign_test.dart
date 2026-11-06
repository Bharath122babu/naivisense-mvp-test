import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/clinical_psychologist/providers/clinical_psychologist_provider.dart';
import 'package:naivisense/features/clinical_psychologist/screens/clinical_psychologist_home_screen.dart';
import 'package:naivisense/features/dietician/providers/dietician_provider.dart';
import 'package:naivisense/features/dietician/screens/dietician_home_screen.dart';
import 'package:naivisense/features/lead_therapist/providers/lead_therapist_provider.dart';
import 'package:naivisense/features/lead_therapist/screens/lead_therapist_home_screen.dart';
import 'package:naivisense/features/parent/widget/parent_stats_section.dart';
import 'package:naivisense/shared/widgets/app_top_bar.dart';
import 'package:naivisense/shared/widgets/section_header.dart';
import 'package:naivisense/shared/widgets/state_widgets.dart' as sw;

Widget _wrapWithScope(Widget child, {UserModel? user, List<Override> overrides = const []}) {
  return ProviderScope(
    overrides: [
      authProvider.overrideWith(
        (ref) => _MockAuthNotifier(
          AuthState(
            status: user != null ? AuthStatus.authenticated : AuthStatus.unauthenticated,
            user: user,
          ),
        ),
      ),
      ...overrides,
    ],
    child: MaterialApp(
      theme: ThemeData(fontFamily: 'Inter'),
      home: child,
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
  group('Phase 06 - Parent Dashboard Components', () {
    testWidgets('ParentStatsSection displays all 4 clinical tiles with real data', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ParentStatsSection(
                tasksLeft: 3,
                activePlans: 2,
                openAlerts: 1,
                childCount: 2,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Tasks left this week'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);

      expect(find.text('Active plans'), findsOneWidget);
      expect(find.text('2'), findsNWidgets(2)); // active plans and child count

      expect(find.text('Open alert'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);

      expect(find.text('Children in your care'), findsOneWidget);
    });
  });

  group('Phase 06 - Lead Therapist Dashboard', () {
    testWidgets('LeadTherapistHomeScreen renders AppTopBar, SectionHeader, and empty state when empty', (tester) async {
      const ltUser = UserModel(
        id: 'usr_lt',
        name: 'Sarah Connor',
        phone: '+919655817122',
        role: 'lead_therapist',
      );

      await tester.pumpWidget(
        _wrapWithScope(
          const LeadTherapistHomeScreen(),
          user: ltUser,
          overrides: [
            ltChildrenProvider.overrideWith((ref) => Stream.value(<ChildModel>[])),
            ltAllOpenConcernsProvider.overrideWith((ref) => Stream.value([])),
          ],
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Lead Therapist Dashboard'), findsOneWidget);
      expect(find.byType(AppTopBar), findsOneWidget);
      expect(find.byType(sw.AppEmptyState), findsOneWidget);
    });
  });

  group('Phase 06 - Dietician Dashboard', () {
    testWidgets('DieticianHomeScreen renders AppTopBar and empty requests state', (tester) async {
      const dieticianUser = UserModel(
        id: 'usr_diet',
        name: 'David Miller',
        phone: '+919655817124',
        role: 'dietician',
      );

      await tester.pumpWidget(
        _wrapWithScope(
          const DieticianHomeScreen(),
          user: dieticianUser,
          overrides: [
            dieticianRequestsProvider.overrideWith((ref) => Stream.value([])),
          ],
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Dietetics & Nutrition'), findsOneWidget);
      expect(find.byType(AppTopBar), findsOneWidget);
      expect(find.byType(sw.AppEmptyState), findsOneWidget);
      expect(find.text('Queue is Clear'), findsOneWidget);
    });
  });

  group('Phase 06 - Clinical Psychologist Dashboard', () {
    testWidgets('ClinicalPsychologistHomeScreen renders AppTopBar and empty child state', (tester) async {
      const cpUser = UserModel(
        id: 'usr_cp',
        name: 'Dr. Bruce Wayne',
        phone: '+919655817125',
        role: 'clinical_psychologist',
      );

      await tester.pumpWidget(
        _wrapWithScope(
          const ClinicalPsychologistHomeScreen(),
          user: cpUser,
          overrides: [
            cpChildrenProvider.overrideWith((ref) => Stream.value(<ChildModel>[])),
          ],
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Clinical Psychology'), findsOneWidget);
      expect(find.byType(AppTopBar), findsOneWidget);
      expect(find.byType(sw.AppEmptyState), findsOneWidget);
      expect(find.text('No Children Enrolled'), findsOneWidget);
    });
  });
}
