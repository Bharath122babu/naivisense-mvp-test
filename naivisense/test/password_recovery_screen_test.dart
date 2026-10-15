import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/features/auth/screens/password_recovery_screen.dart';
import 'package:naivisense/data/repositories/auth_repository.dart';
import 'package:naivisense/data/services/error_handler_service.dart';

class RecoveryRepository implements AuthRepository {
  int requests = 0;
  @override
  Future<void> requestPasswordReset(String email) async {
    requests++;
    if (requests == 1) throw const AppException('Cannot reach the server. Please try again.', code: 'CONNECTION_ERROR', retryable: true);
  }
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('failed recovery displays a message and allows a successful retry', (tester) async {
    final repository = RecoveryRepository();
    await tester.pumpWidget(ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(repository)],
      child: const MaterialApp(home: PasswordRecoveryScreen()),
    ));
    await tester.enterText(find.byType(TextFormField), 'test@example.com');
    await tester.tap(find.text('Send reset link'));
    await tester.pumpAndSettle();
    expect(find.text('Cannot reach the server. Please try again.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.tap(find.text('Send reset link'));
    await tester.pumpAndSettle();
    expect(repository.requests, 2);
    expect(find.textContaining('a reset link will arrive shortly'), findsOneWidget);
    expect(find.text('Cannot reach the server. Please try again.'), findsNothing);
  });
  testWidgets('verification link requires confirmation and no password', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: PasswordRecoveryScreen(
            verification: true,
            token: 'example-token',
          ),
        ),
      ),
    );
    expect(find.text('Verify email'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('verification resend validates the account email', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: PasswordRecoveryScreen(verification: true)),
      ),
    );
    await tester.tap(find.text('Send verification link'));
    await tester.pumpAndSettle();
    expect(find.text('Email is required'), findsOneWidget);
  });
  testWidgets('recovery request shows an email validation error', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: PasswordRecoveryScreen())),
    );
    await tester.tap(find.text('Send reset link'));
    await tester.pumpAndSettle();
    expect(find.text('Email is required'), findsOneWidget);
  });

  testWidgets('reset form requires matching new passwords', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: PasswordRecoveryScreen(token: 'example-token'),
        ),
      ),
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'New password'),
      'new password',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm new password'),
      'different password',
    );
    await tester.tap(find.text('Reset password'));
    await tester.pumpAndSettle();
    expect(find.text('Passwords do not match'), findsOneWidget);
  });
}
