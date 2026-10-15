import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/api/auth_requests.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/auth/screens/register_screen.dart';

class _FakeAuthNotifier extends AuthNotifier {
  int registerCalls = 0;
  String? lastName;
  String? lastCenterName;
  String? lastPhone;
  String? lastEmail;
  String? lastPassword;

  @override
  Future<AuthState> build() async =>
      const AuthState(status: AuthStatus.unauthenticated);

  @override
  Future<void> register({
    required String name,
    required String centerName,
    required String phone,
    required String email,
    required String password,
  }) async {
    registerCalls++;
    lastName = name;
    lastCenterName = centerName;
    lastPhone = phone;
    lastEmail = email;
    lastPassword = password;
  }
}

void main() {
  test('public registration always requests the center-head role', () {
    final request = RegisterRequest(
      name: 'Admin User',
      centerName: 'Example Center',
      phone: '+919876543210',
      email: 'admin@example.com',
      password: 'example password',
    );
    expect(request.toJson(), {
      'name': 'Admin User',
      'center_name': 'Example Center',
      'phone': '+919876543210',
      'email': 'admin@example.com',
      'password': 'example password',
      'role': 'center_head',
    });
  });

  testWidgets('signup explains account scope and rejects an empty form', (
    tester,
  ) async {
    final fake = _FakeAuthNotifier();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authProvider.overrideWith(() => fake)],
        child: const MaterialApp(home: RegisterScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Create your center account'), findsOneWidget);
    expect(find.textContaining('Parents and staff are added'), findsOneWidget);
    await tester.ensureVisible(find.text('Create center account'));
    await tester.tap(find.text('Create center account'));
    await tester.pumpAndSettle();

    expect(fake.registerCalls, 0);
    expect(find.text('Center name is required'), findsOneWidget);
    expect(find.text('Name is required'), findsOneWidget);
    expect(find.text('Mobile number is required'), findsOneWidget);
  });

  testWidgets('valid signup passes the complete phone and exact password', (
    tester,
  ) async {
    final fake = _FakeAuthNotifier();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authProvider.overrideWith(() => fake)],
        child: const MaterialApp(home: RegisterScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Center name'),
      'Example Clinic',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Your full name'),
      'Admin User',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Mobile number'),
      '9876543210',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Recovery email'),
      'admin@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      '  valid password  ',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm password'),
      '  valid password  ',
    );
    await tester.ensureVisible(find.text('Create center account'));
    await tester.tap(find.text('Create center account'));
    await tester.pumpAndSettle();

    expect(fake.registerCalls, 1);
    expect(fake.lastCenterName, 'Example Clinic');
    expect(fake.lastName, 'Admin User');
    expect(fake.lastPhone, '+919876543210');
    expect(fake.lastEmail, 'admin@example.com');
    expect(fake.lastPassword, '  valid password  ');
  });
}
