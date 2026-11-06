import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/parent/widget/session_actions.dart';
import 'package:naivisense/features/sessions/session_hub.dart';

class ParentAuth extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthState(
    status: AuthStatus.authenticated,
    user: UserModel(
      id: 'parent',
      name: 'Parent',
      phone: '9000000001',
      role: 'parent',
    ),
  );
}

class FeedbackApi extends ApiService {
  bool fail = true;
  Map<String, dynamic>? saved;
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? params,
  }) async =>
      Response<T>(requestOptions: RequestOptions(path: path), data: null);
  @override
  Future<Response<T>> post<T>(String path, {dynamic data}) async {
    if (fail)
      throw const AppException(
        'Connection interrupted. Please retry.',
        retryable: true,
      );
    saved = Map<String, dynamic>.from(data as Map);
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: ({'_id': 'feedback', ...saved!}) as T,
    );
  }
}

class StaffAuth extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthState(
    status: AuthStatus.authenticated,
    user: UserModel(
      id: 'staff',
      name: 'Therapist',
      phone: '9000000002',
      role: 'therapist',
    ),
  );
}

class InboxApi extends ApiService {
  String? reply;
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? params,
  }) async => Response<T>(
    requestOptions: RequestOptions(path: path),
    data:
        (path.endsWith('/summary')
                ? {'count': 1, 'average_rating': 4}
                : [
                    {
                      '_id': 'review',
                      'session_id': 'session',
                      'child_name': 'Asha',
                      'rating': 4,
                      'comment': 'Helpful',
                    },
                  ])
            as T,
  );
  @override
  Future<Response<T>> patch<T>(String path, {dynamic data}) async {
    reply = data['reply'];
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: {} as T,
    );
  }
}

class ReadFailureApi extends InboxApi {
  bool failReads = true;
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? params,
  }) async {
    if (failReads)
      throw const AppException('Cannot reach the server.', retryable: true);
    return super.get<T>(path, params: params);
  }
}

void main() {
  testWidgets(
    'failed reviews load offers recovery without claiming an empty inbox',
    (tester) async {
      final api = ReadFailureApi();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(StaffAuth.new),
            apiServiceProvider.overrideWithValue(api),
          ],
          child: const MaterialApp(home: SessionHub(feedbackOnly: true)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Retry loading'), findsOneWidget);
      expect(find.text('No items here yet.'), findsNothing);
      expect(find.textContaining('No session reviews yet.'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      api.failReads = false;
      await tester.tap(find.text('Retry loading'));
      await tester.pumpAndSettle();
      expect(find.text('Helpful'), findsOneWidget);
      expect(find.text('Retry loading'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('staff reply Save becomes enabled after typing', (tester) async {
    final api = InboxApi();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(StaffAuth.new),
          apiServiceProvider.overrideWithValue(api),
        ],
        child: const MaterialApp(home: SessionHub()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reply'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
          .onPressed,
      isNull,
    );
    await tester.enterText(
      find.byType(TextField),
      'Thank you. We will follow up.',
    );
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(api.reply, 'Thank you. We will follow up.');
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'feedback failure preserves the chosen stars and written review for retry',
    (tester) async {
      final api = FeedbackApi();
      final session = SessionModel.fromJson({
        '_id': 'session',
        'child_id': 'child',
        'status': 'completed',
      });
      final form = SessionActions(session: session);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(ParentAuth.new),
            apiServiceProvider.overrideWithValue(api),
          ],
          child: MaterialApp(
            home: Scaffold(body: SingleChildScrollView(child: form)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('4 stars'));
      await tester.enterText(
        find.byType(TextField),
        'Useful session and clear guidance',
      );
      await tester.tap(find.text('Submit feedback'));
      await tester.pumpAndSettle();
      expect(
        find.text('Connection interrupted. Please retry.'),
        findsOneWidget,
      );
      expect(
        (tester.widget<TextField>(find.byType(TextField))).controller!.text,
        'Useful session and clear guidance',
      );
      api.fail = false;
      await tester.tap(find.text('Submit feedback'));
      await tester.pumpAndSettle();
      expect(api.saved!['rating'], 4);
      expect(api.saved!['comment'], 'Useful session and clear guidance');
      expect(find.text('Your feedback has been saved.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  test(
    'missing scores remain absent; assessed zero remains a valid measurement',
    () {
      final missing = SessionNotes.fromJson({});
      expect(missing.averageScore, isNull);
      expect(missing.attentionScore, isNull);
      final partial = SessionNotes.fromJson({
        'attention_score': 0,
        'communication_score': 6,
      });
      expect(partial.motorScore, isNull);
      expect(partial.averageScore, 3);
    },
  );
}
