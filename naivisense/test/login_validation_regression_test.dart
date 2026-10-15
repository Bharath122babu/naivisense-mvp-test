import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/auth/screens/login_screen.dart';

class TestAuth extends AuthNotifier {
  @override
  Future<AuthState> build() async =>
      const AuthState(status: AuthStatus.unauthenticated);
}

void main() {
  testWidgets(
    'correcting a login password clears its field error without another submit',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authProvider.overrideWith(TestAuth.new)],
          child: const MaterialApp(home: LoginScreen()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      final password = find.widgetWithText(TextFormField, 'Password');
      expect(
        find.descendant(
          of: password,
          matching: find.text('Password is required'),
        ),
        findsOneWidget,
      );
      await tester.enterText(password, 'CorrectedPassword123!');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: password,
          matching: find.text('Password is required'),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
