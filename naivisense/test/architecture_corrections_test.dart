import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:naivisense/core/constants/app_constants.dart';
import 'package:naivisense/data/models/goal.dart';
import 'package:naivisense/data/repositories/goals_repository.dart';
import 'package:naivisense/data/repositories/sessions_repository.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/sessions/session_hub.dart';
import 'api_error_handling_test.dart' as support;

class BranchAuth extends AuthNotifier {
  final String role;
  BranchAuth(this.role);
  @override
  Future<AuthState> build() async => AuthState(
    status: AuthStatus.authenticated,
    user: UserModel(
      id: 'editor',
      name: 'Tester',
      phone: '9000000001',
      role: role,
    ),
  );
}

class HistoryApi extends ApiService {
  final offsets = <int>[];
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? params,
  }) async {
    expect(path, '/sessions');
    expect(params?['childId'], 'child');
    final offset = params!['offset'] as int;
    offsets.add(offset);
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data:
          [
                {
                  '_id': 'session-$offset',
                  'child_name': 'History page $offset',
                  'child_id': 'child',
                  'status': 'completed',
                },
              ]
              as T,
      headers: Headers.fromMap({
        if (offset == 0) 'x-next-offset': ['25'],
      }),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({AppConstants.keyUserId: 'editor'});
    FlutterSecureStorage.setMockInitialValues({
      AppConstants.keyAccessToken: 'synthetic',
    });
  });

  test(
    'session pages preserve continuation and never fetch hidden extra pages',
    () async {
      final offsets = <int>[];
      final api = ApiService(
        client: support.client(
          support.Adapter((request) {
            final offset = request.queryParameters['offset'] as int;
            offsets.add(offset);
            return ResponseBody.fromString(
              jsonEncode([
                {'_id': 'session-$offset', 'child_id': 'child'},
              ]),
              200,
              headers: {
                Headers.contentTypeHeader: ['application/json'],
                if (offset == 0) 'x-next-offset': ['25'],
              },
            );
          }),
        ),
      );
      final repository = SessionsRepository(api);
      final first = await repository.getSessionPage(childId: 'child');
      expect(first.items.single.id, 'session-0');
      expect(first.nextOffset, 25);
      expect(offsets, [0]);
      final last = await repository.getSessionPage(
        childId: 'child',
        offset: first.nextOffset!,
      );
      expect(last.hasMore, false);
      expect(offsets, [0, 25]);
    },
  );

  test(
    'clinical edits keep the original version and surface conflicts without retry',
    () async {
      var calls = 0;
      final api = ApiService(
        client: support.client(
          support.Adapter((request) {
            calls++;
            expect((request.data as Map)['expected_version'], 1);
            if (calls == 1) {
              return support.jsonBody({
                '_id': 'goal',
                'title': 'New text',
                'version': 2,
              }, 200);
            }
            return support.jsonBody({
              'error': {
                'code': 'EDIT_CONFLICT',
                'message': 'Refresh and compare before saving.',
                'retryable': false,
              },
            }, 409);
          }),
        ),
      );
      final repository = GoalsRepository(api);
      final original = GoalModel.fromJson({'_id': 'goal', 'version': 1});
      final saved = await repository.update(original, {'title': 'New text'});
      expect(saved.version, 2);
      await expectLater(
        repository.update(original, {'title': 'Stale text'}),
        throwsA(
          isA<AppException>().having(
            (error) => error.code,
            'code',
            'EDIT_CONFLICT',
          ),
        ),
      );
      expect(calls, 2);
    },
  );

  for (final role in ['parent', 'therapist', 'center_head']) {
    testWidgets('$role can open scoped history and load the next page', (
      tester,
    ) async {
      final api = HistoryApi();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(() => BranchAuth(role)),
            apiServiceProvider.overrideWithValue(api),
          ],
          child: const MaterialApp(
            home: Scaffold(body: SessionHistoryButton(childId: 'child')),
          ),
        ),
      );
      await tester.tap(find.text('Browse all sessions'));
      await tester.pumpAndSettle();
      expect(find.text('History page 0'), findsOneWidget);
      await tester.tap(find.text('Load more'));
      await tester.pumpAndSettle();
      expect(find.text('History page 25'), findsOneWidget);
      expect(api.offsets, [0, 25]);
      expect(find.text('Load more'), findsNothing);
    });
  }
}
