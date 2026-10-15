import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/core/routing/account_access.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/auth/screens/account_password_screen.dart';

class AccountNotifier extends AuthNotifier {
  int changes = 0;
  @override
  Future<AuthState> build() async => const AuthState(
    status: AuthStatus.authenticated,
    user: UserModel(
      id: 'user',
      name: 'Parent',
      phone: '+919876543210',
      role: 'parent',
      mustChangePassword: true,
    ),
  );
  @override
  Future<void> changePassword(String current, String next) async {
    changes++;
    throw const AppException(
      'Current password is incorrect',
      code: 'WRONG_PASSWORD',
    );
  }
}

void main() {
  UserModel user({
    String role = 'parent',
    String status = 'active',
    bool temporary = false,
  }) => UserModel(
    id: 'u',
    name: 'User',
    phone: '+919876543210',
    role: role,
    centreStatus: status,
    mustChangePassword: temporary,
  );
  test(
    'temporary password takes precedence over records and centre status',
    () {
      expect(
        accountAccessRedirect(
          user(temporary: true, status: 'pending'),
          '/parent-home',
        ),
        '/change-password',
      );
      expect(
        accountAccessRedirect(user(temporary: true), '/change-password'),
        isNull,
      );
    },
  );
  test('pending and suspended accounts cannot enter a clinical home', () {
    for (final status in ['pending', 'rejected', 'suspended']) {
      expect(
        accountAccessRedirect(user(status: status), '/parent-home'),
        '/centre-status',
      );
      expect(
        accountAccessRedirect(user(status: status), '/centre-status'),
        isNull,
      );
    }
  });
  test(
    'only the head can edit an inactive centre; platform admin is exempt',
    () {
      expect(
        accountAccessRedirect(
          user(role: 'center_head', status: 'pending'),
          '/centre-profile',
        ),
        isNull,
      );
      expect(
        accountAccessRedirect(user(status: 'pending'), '/centre-profile'),
        '/centre-status',
      );
      expect(
        accountAccessRedirect(
          user(role: 'platform_admin', status: 'pending'),
          '/platform-admin-home',
        ),
        isNull,
      );
      expect(accountAccessRedirect(user(), '/parent-home'), isNull);
    },
  );
  testWidgets('invitation requires matching strong passwords', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: AccountPasswordScreen(
            acceptingInvite: true,
            invitationToken: 'synthetic',
          ),
        ),
      ),
    );
    expect(
      find.widgetWithText(TextFormField, 'Current password'),
      findsNothing,
    );
    await tester.enterText(find.byType(TextFormField).first, 'short');
    await tester.enterText(find.byType(TextFormField).last, 'different');
    await tester.tap(find.text('Activate account'));
    await tester.pump();
    expect(find.text('Use 12–128 characters'), findsOneWidget);
    expect(find.text('Passwords do not match'), findsOneWidget);
  });
  testWidgets('incomplete invitation displays an actionable error', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: AccountPasswordScreen(acceptingInvite: true)),
      ),
    );
    for (final field in [
      find.byType(TextFormField).first,
      find.byType(TextFormField).last,
    ]) {
      await tester.enterText(field, 'chosenpassword123');
    }
    await tester.tap(find.text('Activate account'));
    await tester.pumpAndSettle();
    expect(find.text('Open the complete invitation link.'), findsOneWidget);
  });
  testWidgets(
    'wrong current password leaves the account form usable for retry',
    (tester) async {
      final notifier = AccountNotifier();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authProvider.overrideWith(() => notifier)],
          child: const MaterialApp(home: AccountPasswordScreen()),
        ),
      );
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'incorrect');
      await tester.enterText(fields.at(1), 'chosenpassword123');
      await tester.enterText(fields.at(2), 'chosenpassword123');
      for (var attempt = 0; attempt < 2; attempt++) {
        await tester.ensureVisible(find.text('Save password'));
        await tester.tap(find.text('Save password'));
        await tester.pumpAndSettle();
        expect(find.text('Current password is incorrect'), findsOneWidget);
      }
      expect(notifier.changes, 2);
    },
  );
}
