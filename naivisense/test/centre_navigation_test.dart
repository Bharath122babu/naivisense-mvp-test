import 'package:flutter/material.dart';
import 'package:naivisense/data/models/chat_message.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/repositories/chatbot_repository.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/center_head/providers/center_head_provider.dart';
import 'package:naivisense/features/center_head/screens/center_head_home_screen.dart';
import 'package:naivisense/features/center_head/widgets/recent_activity_section.dart';
import 'package:naivisense/features/parent/screens/chatbot_screen.dart';
import 'package:naivisense/features/sessions/session_hub.dart';

class ReviewsApi extends ApiService {
  final List<String> reads = [];
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? params,
  }) async {
    reads.add(path);
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data:
          (path.endsWith('/summary')
                  ? {'count': 0, 'average_rating': null}
                  : [])
              as T,
    );
  }
}

class CentreAuth extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthState(
    status: AuthStatus.authenticated,
    user: UserModel(
      id: 'head',
      name: 'Drishya Sen',
      phone: '',
      role: 'center_head',
    ),
  );
}

class ChatService extends ChatbotRepository {
  ChatService() : super(ApiService());
  int calls = 0;
  @override
  Future<ChatThreadModel> getOrCreateThread({String? childId, String? childName}) async => ChatThreadModel(id: 'thread', parentId: 'head', childId: childId!, childName: 'Aarav Nandan', isActive: true, createdAt: DateTime(2026));
  @override
  Future<List<ChatMessageModel>> getMessages(String threadId) async => [];
  @override
  Future<Map<String, dynamic>> status() async {
    calls++;
    return {
      'configured': false,
      'clinical_tasks_enabled': true,
      'speech_input_enabled': false,
    };
  }
}

const child = ChildModel(
  id: 'child-one',
  name: 'Aarav Nandan',
  parentName: 'Naveen Nandan',
  centerId: 'head',
  parentId: 'parent-one',
  therapists: [],
  diagnosis: [],
  ageYears: 5,
  severity: 'moderate',
);

Future<ChatService> pumpCentre(
  WidgetTester tester, {
  double width = 390,
  double scale = 1,
  ReviewsApi? reviews,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final chat = ChatService();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith(CentreAuth.new),
        chatbotRepositoryProvider.overrideWithValue(chat),
        apiServiceProvider.overrideWithValue(reviews ?? ReviewsApi()),
        centerChildrenProvider.overrideWith((ref) async => [child]),
        therapistsOverviewProvider.overrideWith((ref) async => []),
        allParentsProvider.overrideWith((ref) async => []),
        centerPaymentsSummaryProvider.overrideWith((ref) async => {}),
        centerPendingVerificationsProvider.overrideWith((ref) async => []),
        centreRecentSessionsProvider.overrideWith((ref) async => []),
      ],
      child: MaterialApp(
        builder: (context, body) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: body!,
        ),
        home: const CenterHeadHomeScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return chat;
}

Future<void> tab(WidgetTester tester, String title) async {
  await tester.tap(
    find.descendant(of: find.byType(NavigationBar), matching: find.text(title)),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'reviews destination loads feedback directly and contains no repeated administration or history',
    (tester) async {
      final api = ReviewsApi();
      await pumpCentre(tester, reviews: api);
      expect(api.reads, isEmpty);
      await tab(tester, 'Reviews');
      final hub = tester.widget<SessionHub>(find.byType(SessionHub));
      expect(hub.embedded && hub.feedbackOnly, isTrue);
      expect(api.reads, ['/session-feedback/summary', '/session-feedback']);
      for (final label in [
        'More',
        'Calendar',
        'Payments',
        'Notifications',
        'Session outcomes',
        'My profile',
        'Settings',
        'Sign out',
      ]) {
        expect(find.text(label), findsNothing, reason: label);
      }
      await tester.tap(find.text('Change requests'));
      await tester.pumpAndSettle();
      expect(api.reads.last, '/session-change-requests');
      await tester.tap(find.text('Follow-ups'));
      await tester.pumpAndSettle();
      expect(api.reads.last, '/session-follow-ups');
      expect(api.reads, isNot(contains('/sessions')));
      expect(api.reads, isNot(contains('/notifications')));
    },
  );
  testWidgets(
    'three destinations separate AI and feedback from Home without eager AI reads',
    (tester) async {
      final chat = await pumpCentre(tester);
      expect(find.byType(NavigationDestination), findsNWidgets(3));
      expect(find.text('Care coordination'), findsNothing);
      expect(find.text('Session feedback & follow-up'), findsNothing);
      expect(chat.calls, 0);
      await tab(tester, 'Reviews');
      expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Reviews')), findsOneWidget);
      expect(find.byType(SessionHub), findsOneWidget);
      expect(find.text('Manage references'), findsNothing);
      expect(chat.calls, 0);
      await tab(tester, 'AI Workspace');
      expect(find.text('Manage references'), findsOneWidget);
      expect(find.text('Session feedback & follow-up'), findsNothing);
      expect(chat.calls, 1);
    },
  );

  testWidgets(
    'child selection opens the actual child-scoped clinical conversation',
    (tester) async {
      await pumpCentre(tester);
      await tab(tester, 'AI Workspace');
      final button = find.widgetWithText(FilledButton, 'Open child AI chat');
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      await tester.enterText(find.byType(TextFormField), 'Naveen');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aarav Nandan'));
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      final screen = tester.widget<ChatbotScreen>(find.byType(ChatbotScreen));
      expect(screen.initialChild?.id, 'child-one');
      expect(screen.clinical, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Home search survives destination changes; back returns to Home',
    (tester) async {
      await pumpCentre(tester);
      await tester.tap(find.text('Children · 1'));
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      await tester.enterText(field, 'Aarav');
      await tab(tester, 'AI Workspace');
      await tab(tester, 'Home');
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        'Aarav',
      );
      await tab(tester, 'Reviews');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
    },
  );

  for (final width in [320.0, 768.0, 1280.0]) {
    testWidgets('destinations remain usable at ${width}px and large text', (
      tester,
    ) async {
      await pumpCentre(tester, width: width, scale: 2);
      expect(tester.takeException(), isNull);
      for (final title in ['AI Workspace', 'Reviews', 'Home']) {
        await tab(tester, title);
        expect(tester.takeException(), isNull, reason: title);
      }
      if (width == 320) {
        await tester.tap(find.byIcon(Icons.menu));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(Drawer), const Offset(0, -700));
        await tester.pumpAndSettle();
        expect(find.text('Logout'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  }
}
