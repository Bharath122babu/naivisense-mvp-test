import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:naivisense/data/models/chat_message.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/repositories/chatbot_repository.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/features/parent/screens/chatbot_screen.dart';
import 'package:naivisense/data/services/voice_input_service.dart';
import 'voice_input_service_test.dart' show FakeVoiceRecognizer;

class FakeChatRepository extends ChatbotRepository {
  FakeChatRepository() : super(ApiService());
  bool speechEnabled = false;
  String? lastInputMode;
  String? lastMessage;
  Object? initError;
  Object? sendError;
  String? replyChildId;
  String? replyChildName;
  int parentCreates = 0;
  int clinicalCalls = 0;
  String? requestedName;
  String? requestedId;
  List<ChatMessageModel> prior = [];
  @override
  Future<ChatThreadModel> getOrCreateThread({
    String? childId,
    String? childName,
  }) async {
    parentCreates++;
    requestedName = childName;
    requestedId = childId;
    if (initError != null) throw initError!;
    return ChatThreadModel(
      id: 'internal-thread-${childId ?? 'second-child'}',
      parentId: 'internal-parent',
      childId: childId ?? 'second-child',
      childName: childName ?? 'Riya',
      isActive: true,
      createdAt: DateTime(2026),
    );
  }

  @override
  Future<List<ChatMessageModel>> getMessages(String threadId) async => [];
  @override
  Future<Map<String, dynamic>> resolveChildName(String name) async => {
    'child_id': 'second-child',
    'child_name': name,
  };
  @override
  Future<Map<String, dynamic>> status() async => {
    'configured': true,
    'speech_input_enabled': speechEnabled,
  };
  ChatMessageModel answer() => ChatMessageModel(
    id: 'reply',
    childId: replyChildId,
    childName: replyChildName,
    threadId: 'internal-thread',
    role: 'assistant',
    content: 'Use the published routine [H1].',
    createdAt: DateTime(2026),
    contextSources: ['H1: Home routine'],
  );
  @override
  Future<ChatMessageModel> sendMessage(
    String threadId,
    String message, {
    String inputMode = 'text',
  }) async {
    lastInputMode = inputMode;
    lastMessage = message;
    if (sendError != null) throw sendError!;
    return answer();
  }

  @override
  Future<ChatMessageModel> clinicalChat({
    String? childId,
    String? childName,
    required String message,
    String inputMode = 'text',
    required List<ChatMessageModel> history,
  }) async {
    clinicalCalls++;
    requestedId = childId;
    requestedName = childName;
    prior = history;
    if (sendError != null) throw sendError!;
    return answer();
  }
}

Future<void> showChat(
  WidgetTester tester,
  FakeChatRepository repository, {
  ChildModel? child,
  bool clinical = false,
  VoiceInputService? voice,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        chatbotRepositoryProvider.overrideWithValue(repository),
        if (voice != null) voiceInputProvider.overrideWith((ref) => voice),
      ],
      child: MaterialApp(
        home: ChatbotScreen(initialChild: child, clinical: clinical),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final clinical in [false, true]) {
    for (final failure in [
      (504, 'AI_TIMEOUT', 'AI took too long to respond.'),
      (503, 'AI_BUSY', 'AI is handling other requests.'),
      (429, 'AI_PROVIDER_QUOTA', 'AI usage limit reached.'),
      (500, 'INTERNAL_ERROR', 'AI could not answer right now.'),
    ]) {
      testWidgets(
        'Chat keeps input with actionable ${failure.$2}, clinical=$clinical',
        (tester) async {
          final options = RequestOptions(path: '/ai/chat', method: 'POST');
          final repo = FakeChatRepository()
            ..sendError = DioException(
              requestOptions: options,
              type: DioExceptionType.badResponse,
              response: Response(
                requestOptions: options,
                statusCode: failure.$1,
                data: {
                  'error': {
                    'code': failure.$2,
                    'message': 'SECRET provider internals',
                    'retryable': true,
                  },
                },
              ),
            );
          await showChat(
            tester,
            repo,
            clinical: clinical,
            child: clinical
                ? const ChildModel(
                    id: 'clinical-child',
                    name: 'Riya',
                    ageYears: 6,
                    diagnosis: [],
                    severity: 'mild',
                    centerId: 'centre',
                    therapists: [],
                    parentId: 'parent',
                  )
                : null,
          );
          await tester.enterText(
            find.byType(TextField),
            'What is the plan today?',
          );
          await tester.tap(find.byIcon(Icons.send_rounded));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(
            tester.widget<TextField>(find.byType(TextField)).controller!.text,
            'What is the plan today?',
          );
          expect(find.textContaining(failure.$3), findsOneWidget);
          expect(find.textContaining('Your message is kept'), findsOneWidget);
          expect(find.textContaining('changes were saved'), findsNothing);
          expect(find.textContaining('SECRET'), findsNothing);
          expect(find.byType(SelectableText), findsNothing);
        },
      );
    }
  }
  testWidgets('voice transcript is editable and never sends automatically', (
    tester,
  ) async {
    final repository = FakeChatRepository()..speechEnabled = true;
    final driver = FakeVoiceRecognizer();
    final voice = VoiceInputService(driver);
    await showChat(tester, repository, voice: voice);
    await tester.tap(find.byTooltip('Start voice input'));
    await tester.pumpAndSettle();
    driver.result!('Riya attention');
    await tester.pump();
    expect(repository.lastMessage, isNull);
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      'Riya attention',
    );
    await tester.tap(find.byTooltip('Stop voice input'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).last,
      'Review Riya attention this week',
    );
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(repository.lastMessage, 'Review Riya attention this week');
    expect(repository.lastInputMode, 'speech');
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'explicit child switch keeps cancelled drafts and clears previous child bubbles on success',
    (tester) async {
      const child = ChildModel(
        id: 'first-child',
        name: 'Riya',
        ageYears: 6,
        diagnosis: [],
        severity: 'mild',
        centerId: 'centre',
        therapists: [],
        parentId: 'parent',
      );
      final repo = FakeChatRepository();
      await showChat(tester, repo, child: child, clinical: true);
      await tester.enterText(find.byType(TextField), 'Old child question');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      repo.replyChildId = 'second-child';
      repo.replyChildName = 'Mira Dev';
      await tester.enterText(find.byType(TextField), 'Review Mira Dev');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Riya'), findsOneWidget);
      expect(find.text('Old child question'), findsOneWidget);
      await tester.tap(find.text('Change child'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Review Mira Dev'), findsOneWidget);
      await tester.tap(find.text('Change child'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Mira Dev');
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Mira Dev'), findsOneWidget);
      expect(find.text('Old child question'), findsNothing);
      await tester.enterText(find.byType(TextField), 'What next?');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(repo.requestedId, 'second-child');
      expect(repo.prior.any((m) => m.content == 'Old child question'), isFalse);
    },
  );

  testWidgets('parent automatically shows child name without internal IDs', (
    tester,
  ) async {
    final repo = FakeChatRepository();
    await showChat(tester, repo);
    expect(find.text('Riya'), findsOneWidget);
    expect(find.textContaining('Published plans'), findsOneWidget);
    expect(find.text('internal-child'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
  testWidgets('initialization failure has a working retry', (tester) async {
    final repo = FakeChatRepository()
      ..initError = const AppException(
        'The service is temporarily unavailable. Check whether your changes were saved.',
        code: 'SERVICE_UNAVAILABLE',
        statusCode: 503,
      );
    await showChat(tester, repo);
    expect(
      find.text('AI chat could not load right now. Please try again.'),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    repo.initError = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Riya'), findsOneWidget);
    expect(repo.parentCreates, 2);
  });
  testWidgets('multiple children can be bound by name', (tester) async {
    final repo = FakeChatRepository()
      ..initError = const AppException(
        'Enter a child name',
        code: 'CHILD_REQUIRED',
      );
    await showChat(tester, repo);
    await tester.enterText(find.byType(TextField), 'Riya');
    repo.initError = null;
    await tester.tap(find.text('Open child chat'));
    await tester.pumpAndSettle();
    expect(repo.requestedName, 'Riya');
    expect(find.text('Riya'), findsOneWidget);
  });
  testWidgets('failed send restores message and removes unsaved bubble', (
    tester,
  ) async {
    final repo = FakeChatRepository()
      ..sendError = const AppException(
        'AI unavailable',
        code: 'AI_UPSTREAM_ERROR',
      );
    await showChat(tester, repo);
    await tester.enterText(find.byType(TextField), 'What should we practice?');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'What should we practice?',
    );
    expect(find.byType(SelectableText), findsNothing);
    repo.sendError = null;
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsNWidgets(2));
    expect(find.text('Records supplied to AI'), findsOneWidget);
  });
  testWidgets(
    'clinician uses a saved child-scoped thread and sends only the current message',
    (tester) async {
      const child = ChildModel(
        id: 'clinical-child',
        name: 'Riya',
        ageYears: 6,
        diagnosis: [],
        severity: 'mild',
        centerId: 'centre',
        therapists: [],
        parentId: 'parent',
      );
      final repo = FakeChatRepository();
      await showChat(tester, repo, child: child, clinical: true);
      await tester.enterText(find.byType(TextField), 'Review progress');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(repo.parentCreates, 1);
      expect(repo.clinicalCalls, 0);
      expect(repo.lastMessage, 'Review progress');
      expect(repo.requestedId, 'clinical-child');
      expect(repo.prior, isEmpty);
      expect(
        find.textContaining('Private conversation saved to your account'),
        findsOneWidget,
      );
    },
  );
}
