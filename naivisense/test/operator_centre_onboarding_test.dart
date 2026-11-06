import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/core/theme/app_theme.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/auth/screens/login_screen.dart';
import 'package:naivisense/features/platform_admin/widgets/add_centre_form.dart';
import 'package:naivisense/shared/widgets/trend_chart.dart';

class GuestAuth extends AuthNotifier {
  @override
  Future<AuthState> build() async =>
      const AuthState(status: AuthStatus.unauthenticated);
}

class OnboardingApi extends ApiService {
  int calls = 0;
  Map<String, dynamic>? submitted;
  @override
  Future<Response<T>> post<T>(String path, {dynamic data}) async {
    expect(path, '/users/center-heads');
    calls++;
    submitted = Map<String, dynamic>.from(data as Map);
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 201,
      data:
          <String, dynamic>{
                'profile': {'centre_code': 'NVS-BEN-0001'},
                'invite_url':
                    'https://app.example/#/accept-invite?token=private',
              }
              as T,
    );
  }
}

void main() {
  testWidgets(
    'login keeps membership requests but offers no public centre registration',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authProvider.overrideWith(GuestAuth.new)],
          child: MaterialApp(theme: AppTheme.light, home: const LoginScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Register a new centre'), findsNothing);
      expect(find.text('Join your centre'), findsOneWidget);
    },
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'operator onboarding validates and submits an invitation at ${scale}x text',
      (tester) async {
        final api = OnboardingApi();
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [apiServiceProvider.overrideWithValue(api)],
            child: MaterialApp(
              theme: AppTheme.light,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: Builder(
                  builder: (context) => FilledButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => const AddCentreForm(),
                    ),
                    child: const Text('Open onboarding'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open onboarding'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Create centre'));
        await tester.pumpAndSettle();
        expect(api.calls, 0);
        expect(find.text('Enter centre name'), findsOneWidget);
        for (final entry in {
          'Centre name': 'Care Centre',
          'Centre head name': 'Ananya Sharma',
          'Mobile number': '+91 98765 43210',
          'Centre head email': 'head@example.com',
          'City (optional)': 'Bengaluru',
        }.entries) {
          final field = find.widgetWithText(TextFormField, entry.key);
          await tester.ensureVisible(field);
          await tester.enterText(field, entry.value);
        }
        await tester.ensureVisible(find.text('Create centre'));
        await tester.tap(find.text('Create centre'));
        await tester.pumpAndSettle();
        expect(api.calls, 1);
        expect(api.submitted!['center_name'], 'Care Centre');
        expect(api.submitted!.containsKey('password'), isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'progress charts expose measurements and preserve missing values',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: SingleChildScrollView(
              child: TrendChart(
                title: 'Attention',
                values: [40, null, 65],
                labels: ['October 1', 'October 8', 'October 15'],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('View Attention data'));
      await tester.pumpAndSettle();
      expect(find.text('October 1: 40.0'), findsOneWidget);
      expect(find.text('October 8: Not recorded'), findsOneWidget);
      expect(find.text('October 15: 65.0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
