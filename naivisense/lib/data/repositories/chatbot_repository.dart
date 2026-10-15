import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/api_service.dart';
import '../services/error_handler_service.dart';
import '../models/chat_message.dart';

final chatbotRepositoryProvider = Provider<ChatbotRepository>(
  (ref) => ChatbotRepository(ref.read(apiServiceProvider)),
);

class ChatbotRepository {
  final ApiService _api;
  ChatbotRepository(this._api);

  Future<ChatThreadModel> getOrCreateThread({
    String? childId,
    String? childName,
  }) async {
    try {
      final res = await _api.post(
        '/chatbot/thread',
        data: {'child_id': ?childId, 'child_name': ?childName},
      );
      return ChatThreadModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<Map<String, dynamic>> status() async {
    try {
      final res = await _api.get('/ai/status');
      return res.data as Map<String, dynamic>;
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<Map<String, dynamic>> resolveChildName(String name) async {
    try {
      final result = await _api.get(
        '/ai/children/resolve',
        params: {'name': name},
      );
      return result.data as Map<String, dynamic>;
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<ChatMessageModel> clinicalChat({
    String? childId,
    String? childName,
    required String message,
    String inputMode = 'text',
    required List<ChatMessageModel> history,
  }) async {
    try {
      final recent = history.length > 6
          ? history.sublist(history.length - 6)
          : history;
      final res = await _api.post(
        '/ai/chat',
        data: {
          'child_id': ?childId,
          'child_name': ?childName,
          'message': message,
          'input_mode': inputMode,
          'history': recent
              .map(
                (m) => {
                  'role': m.role,
                  'content': m.content.length > 1800
                      ? m.content.substring(0, 1800)
                      : m.content,
                },
              )
              .toList(),
        },
      );
      return ChatMessageModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<List<ChatThreadModel>> listThreads() async {
    try {
      final res = await _api.get('/chatbot');
      final list = res.data as List<dynamic>;
      return list
          .map((e) => ChatThreadModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<List<ChatMessageModel>> getMessages(String threadId) async {
    try {
      final res = await _api.get('/chatbot/thread/$threadId/messages');
      final list = res.data as List<dynamic>;
      return list
          .map((e) => ChatMessageModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<ChatMessageModel> sendMessage(
    String threadId,
    String message, {
    String inputMode = 'text',
  }) async {
    try {
      final res = await _api.post(
        '/chatbot/thread/$threadId/messages',
        data: {'message': message, 'input_mode': inputMode},
      );
      return ChatMessageModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<void> closeThread(String threadId) async {
    try {
      await _api.patch('/chatbot/thread/$threadId/close', data: {});
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }
}
