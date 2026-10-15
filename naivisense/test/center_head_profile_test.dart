// Coverage for the Centre Head Profile screen — read-only. Uses only
// real, already-available User data (`authProvider`'s cached snapshot —
// no second "get current user" fetch). Editing was removed (a Centre
// Head's own credentials aren't self-editable here), so this only
// covers what the screen still does: display identity/contact info and
// log out.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/center_head/screens/profile_screen.dart';
import 'package:naivisense/data/repositories/google_calendar_repository.dart';
import 'google_calendar_connection_test.dart' show FakeCalendar;

class _FakeAuthNotifier extends AuthNotifier {
  final UserModel initialUser;
  _FakeAuthNotifier(this.initialUser);

  @override
  Future<AuthState> build() async {
    return AuthState(status: AuthStatus.authenticated, user: initialUser);
  }
}

UserModel _user({
  String name = 'Anjali Rao',
  String phone = '98765 43210',
  String? email,
}) {
  return UserModel(id: 'ch1', name: name, phone: phone, role: 'center_head', email: email);
}

Future<void> _pumpProfile(WidgetTester tester, double width, {required UserModel user}) async {
  tester.view.physicalSize = Size(width, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith(() => _FakeAuthNotifier(user)),
        googleCalendarRepositoryProvider.overrideWithValue(FakeCalendar()),
      ],
      child: const MaterialApp(home: CenterHeadProfileScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets('Renders without overflow at ${width.toInt()}px', (tester) async {
      await _pumpProfile(tester, width, user: _user(email: 'anjali@example.com'));
      expect(tester.takeException(), isNull);
      expect(find.text('Anjali Rao'), findsWidgets); // header + info row
      expect(find.text('Center Head'), findsOneWidget);
    });
  }

  testWidgets('Shows phone always; email only when present', (tester) async {
    await _pumpProfile(tester, 390, user: _user());
    expect(tester.takeException(), isNull);
    expect(find.text('98765 43210'), findsOneWidget);
    expect(find.text('Email'), findsNothing);
  });

  testWidgets('Shows email when present', (tester) async {
    await _pumpProfile(tester, 390, user: _user(email: 'anjali@example.com'));
    expect(find.text('anjali@example.com'), findsOneWidget);
  });

  testWidgets('No Centre row is shown — no human-readable centre name exists on UserModel', (
    tester,
  ) async {
    await _pumpProfile(tester, 390, user: _user());
    expect(find.textContaining('Centre'), findsNothing);
  });

  testWidgets('Long name does not overflow', (tester) async {
    await _pumpProfile(tester, 390, user: _user(name: 'Anjaliprabha Venkataraman-Subramaniam'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('No edit affordance is shown — the profile is read-only', (tester) async {
    await _pumpProfile(tester, 390, user: _user(email: 'anjali@example.com'));
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('Save'), findsNothing);
  });

  testWidgets('Logout button is present', (tester) async {
    await _pumpProfile(tester, 390, user: _user());
    expect(find.text('Log out'), findsOneWidget);
    // Not tapped further — logout() drives real navigation/socket teardown
    // covered by the auth flow itself, out of scope for this screen.
  });
}
