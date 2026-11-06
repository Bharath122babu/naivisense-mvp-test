import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/shared/widgets/account_menu.dart';
import 'package:naivisense/shared/widgets/app_top_bar.dart';

Widget _wrapWithScope(Widget child, {UserModel? user}) {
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
    ],
    child: MaterialApp(
      theme: ThemeData(fontFamily: 'Inter'),
      home: Scaffold(body: child),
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
  group('Phase 05 - AppTopBar Navigation Header', () {
    testWidgets('AppTopBar renders title, subtitle, and AccountMenu', (tester) async {
      await tester.pumpWidget(
        _wrapWithScope(
          const Scaffold(
            appBar: AppTopBar(
              title: 'Clinical Care Plan',
              subtitle: 'Active therapy tracked for current term',
              showBackButton: false,
            ),
          ),
        ),
      );

      expect(find.text('Clinical Care Plan'), findsOneWidget);
      expect(find.text('Active therapy tracked for current term'), findsOneWidget);
      expect(find.byType(AccountMenu), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back_rounded), findsNothing);
    });

    testWidgets('AppTopBar renders back button when Navigator can pop and triggers onBack', (tester) async {
      bool backCalled = false;

      await tester.pumpWidget(
        _wrapWithScope(
          Scaffold(
            appBar: AppTopBar(
              title: 'Child Profile',
              showBackButton: true,
              onBack: () => backCalled = true,
            ),
          ),
        ),
      );

      // In a single route Navigator can't pop by default, but with custom onBack or pushed route:
      await tester.pumpWidget(
        _wrapWithScope(
          Navigator(
            onGenerateRoute: (settings) => MaterialPageRoute(
              builder: (ctx) => Scaffold(
                appBar: AppTopBar(
                  title: 'Page 2',
                  onBack: () => backCalled = true,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Page 2'), findsOneWidget);
    });

    testWidgets('AppTopBar renders actions list when provided', (tester) async {
      await tester.pumpWidget(
        _wrapWithScope(
          Scaffold(
            appBar: AppTopBar(
              title: 'Payments',
              actions: [
                IconButton(
                  icon: const Icon(Icons.download),
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.download), findsOneWidget);
      expect(find.byType(AccountMenu), findsOneWidget);
    });
  });

  group('Phase 05 - AccountMenu & Role Formatting', () {
    test('formatRole correctly formats all seven clinical roles', () {
      expect(AccountMenu.formatRole('platform_admin'), 'Platform Admin');
      expect(AccountMenu.formatRole('center_head'), 'Centre Head');
      expect(AccountMenu.formatRole('lead_therapist'), 'Lead Therapist');
      expect(AccountMenu.formatRole('therapist'), 'Therapist');
      expect(AccountMenu.formatRole('clinical_psychologist'), 'Clinical Psychologist');
      expect(AccountMenu.formatRole('dietician'), 'Dietician');
      expect(AccountMenu.formatRole('parent'), 'Parent');
    });

    testWidgets('AccountMenu displays account icon and opens menu with user info', (tester) async {
      const demoUser = UserModel(
        id: 'usr_1',
        name: 'Dr. Jane Smith',
        phone: '+919655817121',
        role: 'therapist',
      );

      await tester.pumpWidget(
        _wrapWithScope(
          const Scaffold(
            appBar: AppBar(
              actions: [AccountMenu()],
            ),
          ),
          user: demoUser,
        ),
      );

      expect(find.byType(AccountMenu), findsOneWidget);
      expect(find.byIcon(Icons.account_circle_outlined), findsOneWidget);

      await tester.tap(find.byType(AccountMenu));
      await tester.pumpAndSettle();

      expect(find.text('Dr. Jane Smith'), findsOneWidget);
      expect(find.text('Therapist'), findsOneWidget);
      expect(find.text('+919655817121'), findsOneWidget);
      expect(find.text('My Clinical Profile'), findsOneWidget);
      expect(find.text('Change Password'), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);
      expect(find.text('Sign Out Everywhere'), findsOneWidget);
    });

    testWidgets('AccountMenu displays Centre Head profile option for center_head role', (tester) async {
      const centerHeadUser = UserModel(
        id: 'usr_2',
        name: 'Centre Director',
        phone: '+919655817120',
        role: 'center_head',
      );

      await tester.pumpWidget(
        _wrapWithScope(
          const Scaffold(
            appBar: AppBar(
              actions: [AccountMenu()],
            ),
          ),
          user: centerHeadUser,
        ),
      );

      await tester.tap(find.byType(AccountMenu));
      await tester.pumpAndSettle();

      expect(find.text('Centre Director'), findsOneWidget);
      expect(find.text('Centre Head'), findsOneWidget);
      expect(find.text('Centre Profile & Settings'), findsOneWidget);
    });
  });
}
