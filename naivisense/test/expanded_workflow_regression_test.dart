import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/data/models/diet_plan.dart';
import 'package:naivisense/data/repositories/diet_plans_repository.dart';
import 'package:naivisense/data/repositories/diet_requests_repository.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/features/dietician/screens/create_diet_chart_screen.dart';
import 'package:naivisense/features/therapist/widgets/child_dropdown.dart';
import 'package:naivisense/core/utils/money.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart'
    as therapist;
import 'package:naivisense/features/therapist/screens/session_notes_screen.dart';

class PrivateDraftApi extends ApiService {
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? params,
  }) async => Response<T>(
    requestOptions: RequestOptions(path: path),
    data: ({'data': null}) as T,
  );
  @override
  Future<Response<T>> put<T>(String path, {dynamic data}) async => Response<T>(
    requestOptions: RequestOptions(path: path),
    data: ({'saved': true}) as T,
  );
}

class DietApi extends ApiService {
  Map<String, dynamic>? payload;
  int creates = 0;
  bool failRequest = false;
  @override
  Future<Response<T>> post<T>(String path, {dynamic data}) async {
    expect(path, '/diet-plans');
    creates++;
    payload = Map<String, dynamic>.from(data as Map);
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data:
          {
                ...payload!,
                '_id': 'plan',
                'child_id': 'child',
                'therapist_id': 'dietician',
              }
              as T,
    );
  }

  @override
  Future<Response<T>> patch<T>(String path, {dynamic data}) async {
    if (failRequest)
      throw const AppException(
        'Request could not be updated',
        code: 'NETWORK_ERROR',
      );
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: <String, dynamic>{} as T,
    );
  }
}

class CapturingNotes extends therapist.SessionNotesNotifier {
  Map<String, dynamic>? payload;
  @override
  Future<void> update(String sessionId, Map<String, dynamic> notes) async {
    payload = notes;
  }
}

class ForbiddenApi extends ApiService {
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? params,
  }) async {
    throw const AppException(
      'Child is not assigned to this therapist',
      code: 'FORBIDDEN',
    );
  }
}

Future<void> dietScreen(
  WidgetTester tester,
  DietApi api, {
  String? requestId,
}) async {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        dietPlansRepositoryProvider.overrideWithValue(DietPlansRepository(api)),
        dietRequestsRepositoryProvider.overrideWithValue(
          DietRequestsRepository(api),
        ),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CreateDietChartScreen(
                    childId: 'child',
                    requestId: requestId,
                  ),
                ),
              ),
              child: const Text('Open chart'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open chart'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Meal Name *'),
    'Breakfast',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Ingredients (comma-separated)'),
    'Oats, Banana',
  );
}

void main() {
  test(
    'money rejects NaN/infinity, precision loss and values outside API limits',
    () {
      for (final invalid in [
        'NaN',
        'Infinity',
        '1e30',
        '-1',
        '0',
        '0.001',
        '1.999',
        '1000000.01',
      ]) {
        expect(paymentPaise(invalid), isNull, reason: invalid);
      }
      expect(paymentPaise('123.45'), 12345);
      expect(paymentPaise('0.01'), 1);
      expect(paymentPaise('1000000'), 100000000);
    },
  );
  test(
    'a denied diet plan remains an error instead of pretending no plan exists',
    () async {
      final repo = DietPlansRepository(ForbiddenApi());
      await expectLater(
        repo.getActivePlan('child'),
        throwsA(isA<AppException>()),
      );
      await expectLater(
        repo.getPendingDraft('child'),
        throwsA(isA<AppException>()),
      );
    },
  );
  testWidgets(
    'editing session notes sends empty text to clear previous observations',
    (tester) async {
      final capture = CapturingNotes();
      final session = SessionModel.fromJson({
        '_id': 'session',
        'child_id': 'child',
        'status': 'completed',
        'updated_at': '2026-11-03T12:34:56.123456+00:00',
      });
      const notes = SessionNotes(
        mood: 'calm',
        attentionScore: 5,
        communicationScore: 5,
        motorScore: 5,
        behaviorScore: 5,
        activities: [],
        whatWorked: 'Old text',
        whatDidntWork: 'Old text',
        homework: 'Old text',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            therapist.sessionNotesProvider.overrideWith(() => capture),
            apiServiceProvider.overrideWithValue(PrivateDraftApi()),
          ],
          child: MaterialApp(
            home: SessionNotesScreen(
              session: session,
              childName: 'Child',
              existingNotes: notes,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final field in tester.widgetList<TextFormField>(
        find.byType(TextFormField),
      )) {
        field.controller!.text = '';
      }
      await tester.tap(find.text('Update Notes'));
      await tester.pumpAndSettle();
      expect(capture.payload!['what_worked'], '');
      expect(
        capture.payload!['expected_edit_version'],
        '2026-11-03T12:34:56.123456+00:00',
      );
      expect(capture.payload!['what_didnt_work'], '');
      expect(capture.payload!['homework'], '');
    },
  );
  testWidgets(
    'dietician saves a backend-valid title and foods, not discarded ingredients',
    (tester) async {
      final api = DietApi();
      await dietScreen(tester, api);
      await tester.ensureVisible(find.text('Save Diet Chart'));
      await tester.tap(find.text('Save Diet Chart'));
      await tester.pumpAndSettle();
      expect(api.payload!['title'], isNotEmpty);
      final meal = (api.payload!['meals'] as List).single as Map;
      expect(meal['foods'], [
        {'name': 'Oats'},
        {'name': 'Banana'},
      ]);
      expect(meal.containsKey('ingredients'), isFalse);
    },
  );
  testWidgets(
    'saving diet succeeds once when subsequent request completion fails',
    (tester) async {
      final api = DietApi()..failRequest = true;
      await dietScreen(tester, api, requestId: 'request');
      await tester.ensureVisible(find.text('Save Diet Chart'));
      await tester.tap(find.text('Save Diet Chart'));
      await tester.pumpAndSettle();
      expect(api.creates, 1);
      expect(find.textContaining('Diet chart saved'), findsOneWidget);
      expect(find.text('Save Diet Chart'), findsNothing);
    },
  );
  testWidgets(
    'child selection keeps a required field during loading and errors',
    (tester) async {
      for (final children in [
        const AsyncLoading<List<Never>>(),
        AsyncError<List<Never>>(Exception('Offline'), StackTrace.empty),
      ]) {
        final form = GlobalKey<FormState>();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Form(
                key: form,
                child: ChildDropdown(
                  children: children,
                  selectedChildId: 'removed',
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        );
        expect(form.currentState!.validate(), isFalse);
      }
    },
  );
  testWidgets('removed child selection does not crash or pass validation', (
    tester,
  ) async {
    final form = GlobalKey<FormState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Form(
            key: form,
            child: ChildDropdown(
              children: const AsyncData([]),
              selectedChildId: 'removed',
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(form.currentState!.validate(), isFalse);
  });
  test('plan edits preserve centre clock information', () {
    final json = <String, dynamic>{'center_utc_offset_seconds': 19800};
    expect(
      HomePlanModel.fromJson(
        json,
      ).copyWith(title: 'Updated').centerUtcOffsetSeconds,
      19800,
    );
    expect(
      DietPlanModel.fromJson(
        json,
      ).copyWith(title: 'Updated').centerUtcOffsetSeconds,
      19800,
    );
  });
}
