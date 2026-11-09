// Coverage for the Therapist Home screen shell — restyled to match
// ParentHomeScreen's: a SliverSafeArea header + SliverToBoxAdapter
// content, and a desktop-only persistent icon sidebar (replacing the
// same mobile layout simply stretched wider). Every provider below is
// overridden directly (not a repository fake) since these are plain
// FutureProviders with no side effects to simulate.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/repositories/verification_repository.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart';
import 'package:naivisense/features/therapist/screens/therapist_home_screen.dart';
import 'package:naivisense/shared/widgets/brand_logo.dart';

class _FakeAuthNotifier extends AuthNotifier {
  @override
  Future<AuthState> build() async {
    return const AuthState(
      status: AuthStatus.authenticated,
      user: UserModel(
        id: 't1',
        name: 'Priyanka Verma',
        phone: '999',
        role: 'therapist',
      ),
    );
  }
}

Future<void> _pumpAt(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith(_FakeAuthNotifier.new),
        therapistNotesOwedProvider.overrideWith((ref) async => 1),
        therapistChildrenProvider.overrideWith((ref) async => <ChildModel>[]),
        therapistSessionsProvider.overrideWith((ref) async => <SessionModel>[]),
        therapistPendingVerificationsProvider.overrideWith(
          (ref) async => <VerificationItem>[],
        ),
      ],
      child: const MaterialApp(home: TherapistHomeScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets('Renders without error at ${width.toInt()}px', (tester) async {
      await _pumpAt(tester, width);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Workspace navigation and account actions have one entry per breakpoint',
    (tester) async {
      for (final width in [1280.0, 768.0, 390.0]) {
        await _pumpAt(tester, width);
        expect(tester.takeException(), isNull);
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.text('AI Workspace'), findsOneWidget);
        expect(find.text('Reviews & Feedback'), findsOneWidget);
        expect(find.byTooltip('Refresh care data'), findsOneWidget);
        expect(find.byTooltip('My Profile'), findsOneWidget);
        expect(find.byTooltip('Logout'), findsOneWidget);
        expect(find.text('1 past session still needs notes.'), findsOneWidget);
        expect(
          find.byType(BrandLogo),
          width >= 1024 ? findsOneWidget : findsNothing,
        );
      }
    },
  );

  testWidgets('Scheduling remains accessible at mobile, tablet and desktop', (
    tester,
  ) async {
    await _pumpAt(tester, 390);
    expect(find.byType(FloatingActionButton), findsOneWidget);

    await _pumpAt(tester, 768);
    expect(find.byType(FloatingActionButton), findsOneWidget);

    await _pumpAt(tester, 1280);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });
}
