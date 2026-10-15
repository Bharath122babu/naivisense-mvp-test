// Coverage for the Therapist Profile screen — built this turn since no
// self-profile screen existed at all before, and no Claude Design
// section covers it (confirmed against the approved design file, same
// situation as "Reports"). Uses only real, already-available User data
// and the backend's real, minimal edit contract (name only).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/repositories/auth_repository.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/therapist/screens/therapist_profile_screen.dart';

class _FakeAuthNotifier extends AuthNotifier {
  final UserModel initialUser;
  _FakeAuthNotifier(this.initialUser);

  @override
  Future<AuthState> build() async {
    return AuthState(status: AuthStatus.authenticated, user: initialUser);
  }
}

class _FakeAuthRepository extends AuthRepository {
  UserModel Function(String name)? onUpdate;
  Object? error;

  _FakeAuthRepository({this.onUpdate, this.error}) : super(ApiService());

  @override
  Future<UserModel> updateMe({required String name}) async {
    if (error != null) throw error!;
    return onUpdate!(name);
  }
}

UserModel _user({
  String name = 'Priyanka Verma',
  String phone = '9999999999',
  String? email,
  DateTime? createdAt,
}) {
  return UserModel(
    id: 't1',
    name: name,
    phone: phone,
    role: 'therapist',
    email: email,
    createdAt: createdAt,
  );
}

Future<void> _pumpProfile(
  WidgetTester tester,
  double width, {
  required UserModel user,
  AuthRepository? authRepository,
}) async {
  tester.view.physicalSize = Size(width, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith(() => _FakeAuthNotifier(user)),
        if (authRepository != null)
          authRepositoryProvider.overrideWithValue(authRepository),
      ],
      child: const MaterialApp(home: TherapistProfileScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets('Renders without error at ${width.toInt()}px', (tester) async {
      await _pumpProfile(
        tester,
        width,
        user: _user(email: 'priyanka@example.com', createdAt: DateTime(2025, 3, 1)),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Priyanka Verma'), findsOneWidget);
      expect(find.text('Therapist'), findsOneWidget);
    });
  }

  testWidgets('Shows phone always; email and member-since only when present', (
    tester,
  ) async {
    await _pumpProfile(tester, 390, user: _user());
    expect(tester.takeException(), isNull);
    expect(find.text('9999999999'), findsOneWidget);
    expect(find.text('Email'), findsNothing);
    expect(find.text('Member since'), findsNothing);
  });

  testWidgets('Shows email and member-since when present', (tester) async {
    await _pumpProfile(
      tester,
      390,
      user: _user(email: 'priyanka@example.com', createdAt: DateTime(2025, 3, 1)),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('priyanka@example.com'), findsOneWidget);
    expect(find.text('Mar 2025'), findsOneWidget);
  });

  testWidgets('Long name does not overflow', (tester) async {
    await _pumpProfile(
      tester,
      390,
      user: _user(name: 'Priyankashree Venkataraman-Subramaniam'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Editing the name updates the displayed name via the repository', (
    tester,
  ) async {
    UserModel? capturedUpdate;
    await _pumpProfile(
      tester,
      390,
      user: _user(name: 'Priyanka Verma'),
      authRepository: _FakeAuthRepository(
        onUpdate: (name) {
          final updated = _user(name: name);
          capturedUpdate = updated;
          return updated;
        },
      ),
    );

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Edit name'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Priyanka Sharma');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(capturedUpdate?.name, 'Priyanka Sharma');
    expect(find.text('Priyanka Sharma'), findsOneWidget);
  });

  testWidgets('Shows an error snackbar when the update fails, keeps old name', (
    tester,
  ) async {
    await _pumpProfile(
      tester,
      390,
      user: _user(name: 'Priyanka Verma'),
      authRepository: _FakeAuthRepository(error: 'network error'),
    );

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'New Name');
    await tester.tap(find.text('Save'));
    // Not pumpAndSettle: the error is now shown via AppToast, which stays
    // up for a real 5 seconds before auto-dismissing — settling fully
    // here would run straight past it before this assertion ever sees it.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Could not update name'), findsOneWidget);
    expect(find.text('Priyanka Verma'), findsOneWidget);
  });

  testWidgets('Logout button is present and tappable', (tester) async {
    await _pumpProfile(tester, 390, user: _user());
    expect(find.text('Log out'), findsOneWidget);
    // Not tapped further here — logout() drives real navigation/socket
    // teardown covered by the auth flow itself, out of scope for this
    // screen's own tests.
  });
}
