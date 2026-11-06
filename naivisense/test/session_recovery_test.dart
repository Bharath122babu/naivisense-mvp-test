import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:naivisense/core/constants/app_constants.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/repositories/auth_repository.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/data/services/storage_service.dart';
import 'package:naivisense/data/services/socket_service.dart';
import 'package:naivisense/providers/socket_provider.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/auth/screens/session_recovery_screen.dart';
import 'api_error_handling_test.dart'
    show Adapter, client, jsonBody, tokens, unauthorized;

class RecoveryRepository extends AuthRepository {
  RecoveryRepository() : super(ApiService());
  AppException meFailure = const AppException(
    'Offline',
    code: 'CONNECTION_ERROR',
    retryable: true,
  );
  AppException? logoutFailure;
  UserModel? restoredUser;
  Completer<void>? logoutGate;
  Completer<void>? restoreGate;
  int reads = 0, signOuts = 0, globalSignOuts = 0;
  @override
  Future<UserModel> getMe() async {
    reads++;
    await restoreGate?.future;
    if (restoredUser != null) return restoredUser!;
    throw meFailure;
  }

  @override
  Future<void> logout() async {
    signOuts++;
    await logoutGate?.future;
    if (logoutFailure != null) throw logoutFailure!;
    await StorageService.instance.clearAll();
  }

  @override
  Future<void> logoutEverywhere() async {
    globalSignOuts++;
    await logout();
  }
}

class SignedIn extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthState(
    status: AuthStatus.authenticated,
    user: UserModel(
      id: 'user-a',
      name: 'Test user',
      phone: '',
      role: 'center_head',
    ),
    token: 'old-access',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({AppConstants.keyUserId: 'user-a'});
    FlutterSecureStorage.setMockInitialValues({
      AppConstants.keyAccessToken: 'old-access',
      AppConstants.keyRefreshToken: 'old-refresh',
    });
    await StorageService.instance.setLogoutPending(false);
  });
  tearDown(() async => StorageService.instance.setLogoutPending(false));

  test(
    'late session restoration cannot unlock a sign-out in progress',
    () async {
      final repo = RecoveryRepository()
        ..restoredUser = const UserModel(
          id: 'user-a',
          name: 'Test user',
          phone: '',
          role: 'center_head',
        )
        ..restoreGate = Completer<void>()
        ..logoutGate = Completer<void>();
      final c = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(c.dispose);
      final restore = c.read(authProvider.future);
      while (repo.reads == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      final signOut = c.read(authProvider.notifier).logout();
      repo.restoreGate!.complete();
      await restore;
      expect(
        c.read(authProvider).valueOrNull?.status,
        AuthStatus.signOutPending,
      );
      repo.logoutGate!.complete();
      await signOut;
      expect(
        c.read(authProvider).valueOrNull?.status,
        AuthStatus.unauthenticated,
      );
    },
  );

  test(
    'definitive session revocation drops protected state for only the matching account',
    () async {
      final repo = RecoveryRepository()
        ..restoredUser = const UserModel(
          id: 'user-a',
          name: 'Test user',
          phone: '',
          role: 'center_head',
        );
      final c = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(repo),
          socketServiceProvider.overrideWithValue(
            SocketService.forTesting(
              socketFactory: (_, _) =>
                  throw StateError('Realtime unavailable in this test'),
            ),
          ),
        ],
      );
      addTearDown(c.dispose);
      expect(
        (await c.read(authProvider.future)).status,
        AuthStatus.authenticated,
      );
      c.read(revokedSessionProvider.notifier).state = const RevokedSession(
        'other-user',
      );
      expect(
        c.read(authProvider).valueOrNull?.status,
        AuthStatus.authenticated,
      );
      c.read(revokedSessionProvider.notifier).state = const RevokedSession(
        'user-a',
      );
      expect(
        c.read(authProvider).valueOrNull?.status,
        AuthStatus.unauthenticated,
      );
      await Future<void>.delayed(Duration.zero);
      expect(await StorageService.instance.getUserId(), isNull);
    },
  );

  test(
    'refresh revocation notifies the account owner; temporary failures do not',
    () async {
      var notices = 0;
      final api = ApiService(
        client: client(Adapter((_) => jsonBody(unauthorized, 401))),
        refreshClient: client(Adapter((_) => jsonBody(unauthorized, 401))),
        onSessionRevoked: (user) {
          expect(user, 'user-a');
          notices++;
        },
      );
      await expectLater(api.get('/children'), throwsA(isA<Exception>()));
      expect(notices, 1);
    },
  );

  test(
    'offline restoration preserves credentials; definitive 401 clears them on retry',
    () async {
      final repo = RecoveryRepository();
      final c = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(c.dispose);
      expect(
        (await c.read(authProvider.future)).status,
        AuthStatus.unavailable,
      );
      expect(await StorageService.instance.getAccessToken(), 'old-access');
      repo.meFailure = const AppException('Expired', code: 'UNAUTHORIZED');
      c.invalidate(authProvider);
      expect(
        (await c.read(authProvider.future)).status,
        AuthStatus.unauthenticated,
      );
      expect(await StorageService.instance.getAccessToken(), isNull);
    },
  );

  test(
    'sign-out immediately drops account state and remains locked on failure/restart',
    () async {
      final repo = RecoveryRepository()
        ..logoutGate = Completer<void>()
        ..logoutFailure = const AppException(
          'Offline',
          code: 'CONNECTION_ERROR',
        );
      final c = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(repo),
          authProvider.overrideWith(SignedIn.new),
        ],
      );
      addTearDown(c.dispose);
      await c.read(authProvider.future);
      final pending = c.read(authProvider.notifier).logout();
      expect(
        c.read(authProvider).valueOrNull?.status,
        AuthStatus.signOutPending,
      );
      expect(c.read(authProvider).valueOrNull?.user, isNull);
      repo.logoutGate!.complete();
      await pending;
      expect(
        c.read(authProvider).valueOrNull?.status,
        AuthStatus.signOutPending,
      );
      expect(await StorageService.instance.isLogoutPending(), isTrue);
      final restarted = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(restarted.dispose);
      expect(
        (await restarted.read(authProvider.future)).status,
        AuthStatus.signOutPending,
      );
      expect(repo.reads, 0);
      repo.logoutFailure = null;
      await c.read(authProvider.notifier).logout();
      expect(
        c.read(authProvider).valueOrNull?.status,
        AuthStatus.unauthenticated,
      );
      expect(await StorageService.instance.getUserId(), isNull);
      expect(await StorageService.instance.isLogoutPending(), isFalse);
    },
  );

  test(
    'global sign-out scope survives a failed attempt and recovery retry',
    () async {
      final repo = RecoveryRepository()
        ..logoutFailure = const AppException('Offline');
      final c = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(repo),
          authProvider.overrideWith(SignedIn.new),
        ],
      );
      addTearDown(c.dispose);
      await c.read(authProvider.future);
      await c.read(authProvider.notifier).logoutEverywhere();
      repo.logoutFailure = null;
      await c.read(authProvider.notifier).logout();
      expect(repo.globalSignOuts, 2);
      expect(await StorageService.instance.isLogoutPending(), isFalse);
    },
  );

  test(
    'privacy lock blocks account reads before transport but permits revocation with refreshed credentials',
    () async {
      var requests = 0, refreshes = 0;
      final api = ApiService(
        client: client(
          Adapter((options) {
            requests++;
            return options.headers['Authorization'] == 'Bearer new-access'
                ? jsonBody(null, 204)
                : jsonBody(unauthorized, 401);
          }),
        ),
        refreshClient: client(
          Adapter((options) {
            refreshes++;
            return jsonBody(tokens, 200);
          }),
        ),
      );
      await StorageService.instance.setLogoutPending(true);
      await expectLater(
        api.get('/children'),
        throwsA(
          predicate(
            (e) =>
                ErrorHandlerService.handle(e as Object).code ==
                'SIGN_OUT_PENDING',
          ),
        ),
      );
      expect(requests, 0);
      await AuthRepository(api).logout();
      expect(requests, 2);
      expect(refreshes, 1);
      expect(await StorageService.instance.getAccessToken(), isNull);
    },
  );

  testWidgets('recovery offers explicit retry and no account details', (
    tester,
  ) async {
    await StorageService.instance.setLogoutPending(true);
    final repo = RecoveryRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: SessionRecoveryScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Account screens locked'), findsOneWidget);
    expect(find.text('Retry sign-out'), findsOneWidget);
    expect(find.text('Test user'), findsNothing);
    await tester.tap(find.text('Retry sign-out'));
    await tester.pumpAndSettle();
    expect(repo.signOuts, 1);
  });
}
