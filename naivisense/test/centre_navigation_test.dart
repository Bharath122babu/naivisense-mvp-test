import 'package:flutter/material.dart';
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
    'three destinations separate AI and feedback from Home without eager AI reads',
    (tester) async {
      final chat = await pumpCentre(tester);
      expect(find.byType(NavigationDestination), findsNWidgets(3));
      expect(find.text('Care coordination'), findsNothing);
      expect(find.text('Session feedback & follow-up'), findsNothing);
      expect(chat.calls, 0);
      await tab(tester, 'More');
      expect(find.text('Session feedback & follow-up'), findsOneWidget);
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
      await tab(tester, 'More');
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
      for (final title in ['AI Workspace', 'More', 'Home']) {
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
