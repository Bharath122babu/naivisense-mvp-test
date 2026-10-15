import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/features/auth/screens/join_centre_screen.dart';
import 'package:naivisense/features/center_head/screens/join_requests_screen.dart';

class MembershipApi extends ApiService {
  Map<String, dynamic>? submitted;
  Map<String, dynamic>? decision;
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? params,
  }) async {
    final dynamic data = path == '/centre'
        ? {'centre_code': 'NVS-BEN-0001'}
        : [
            {
              '_id': 'application',
              'name': 'Test Parent',
              'phone': '+919876543210',
              'requested_role': 'parent',
              'expires_at': '2026-10-20T12:00:00Z',
            },
          ];
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: data as T,
    );
  }

  @override
  Future<Response<T>> post<T>(String path, {dynamic data}) async {
    final body = Map<String, dynamic>.from(data as Map);
    dynamic result;
    if (path.endsWith('/decision')) {
      decision = body;
      result = {
        'status': 'approved',
        'invite_url': 'https://example.com/#/accept-invite?token=private',
      };
    } else if (path == '/auth/join-status') {
      result = {'status': 'pending', 'message': 'Awaiting centre review.'};
    } else {
      submitted = body;
      result = {
        'receipt': 'private-receipt-value',
        'status': 'pending',
        'message': 'No account has been created.',
      };
    }
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: result as T,
    );
  }
}

void main() {
  for (final width in [360.0, 1280.0]) {
    testWidgets(
      'Join form requests approval without collecting a password at $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final api = MembershipApi();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [apiServiceProvider.overrideWithValue(api)],
            child: const MaterialApp(home: JoinCentreScreen()),
          ),
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Centre ID'),
          'nvs-ben-0001',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Your full name'),
          'Test Parent',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Mobile number with country code'),
          '+919876543210',
        );
        await tester.ensureVisible(find.text('Send for centre approval'));
        await tester.tap(find.text('Send for centre approval'));
        await tester.pumpAndSettle();
        expect(api.submitted?['centre_code'], 'NVS-BEN-0001');
        expect(api.submitted?['requested_role'], 'parent');
        expect(api.submitted?.containsKey('password'), isFalse);
        expect(find.text('No account has been created.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('Approval is disabled until centre confirms identity', (
    tester,
  ) async {
    final api = MembershipApi();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiServiceProvider.overrideWithValue(api)],
        child: const MaterialApp(home: JoinRequestsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('NVS-BEN-0001'), findsOneWidget);
    await tester.tap(find.text('Review and approve'));
    await tester.pumpAndSettle();
    var button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Approve and create invitation'),
    );
    expect(button.onPressed, isNull);
    expect(api.decision, isNull);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Approve and create invitation'),
    );
    expect(button.onPressed, isNotNull);
    await tester.tap(find.text('Approve and create invitation'));
    await tester.pumpAndSettle();
    expect(api.decision, {
      'decision': 'approve',
      'identity_confirmed': true,
      'role': 'parent',
    });
    expect(find.text('Share the invitation'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
