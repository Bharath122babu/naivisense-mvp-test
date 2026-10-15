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
      user: UserModel(id: 't1', name: 'Priyanka Verma', phone: '999', role: 'therapist'),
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

  testWidgets('Desktop sidebar is present at desktop width, absent below it', (
    tester,
  ) async {
    await _pumpAt(tester, 1280);
    expect(tester.takeException(), isNull);
    expect(find.byType(BrandLogo), findsOneWidget);
    expect(find.byTooltip('Refresh'), findsOneWidget);
    expect(find.byTooltip('New Session'), findsOneWidget);
    // "My Profile"/"Logout" exist twice at desktop: once in the sidebar,
    // once in the header's own action icons (both stay rendered at every
    // breakpoint, matching ParentHomeHeader/its sidebar's own redundancy).
    expect(find.byTooltip('My Profile'), findsNWidgets(2));
    expect(find.byTooltip('Logout'), findsNWidgets(2));

    await _pumpAt(tester, 768);
    expect(tester.takeException(), isNull);
    expect(find.byType(BrandLogo), findsNothing);

    await _pumpAt(tester, 390);
    expect(tester.takeException(), isNull);
    expect(find.byType(BrandLogo), findsNothing);
  });

  testWidgets('FAB is present at mobile/tablet, absent at desktop (sidebar covers it)', (
    tester,
  ) async {
    await _pumpAt(tester, 390);
    expect(find.byType(FloatingActionButton), findsOneWidget);

    await _pumpAt(tester, 768);
    expect(find.byType(FloatingActionButton), findsOneWidget);

    await _pumpAt(tester, 1280);
    expect(find.byType(FloatingActionButton), findsNothing);
  });
}
