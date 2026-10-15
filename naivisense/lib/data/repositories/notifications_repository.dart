import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/api_service.dart';
import '../services/error_handler_service.dart';
import '../models/notification.dart';

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
  (ref) => NotificationsRepository(ref.read(apiServiceProvider)),
);

class NotificationsRepository {
  final ApiService _api;
  NotificationsRepository(this._api);

  /// `GET /notifications` — always scoped server-side to the caller's own
  /// notifications (`user_id: user.sub`); no query params exist.
  Future<List<NotificationModel>> getNotifications() async {
    try {
      final res = await _api.get('/notifications');
      final list = res.data as List<dynamic>;
      return list.map((e) => NotificationModel.fromJson(e as Map<String, dynamic>)).toList();
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  /// `PATCH /notifications/:id/read` — no request body; the backend
  /// re-checks the notification belongs to the caller.
  Future<NotificationModel> markRead(String id) async {
    try {
      final res = await _api.patch('/notifications/$id/read');
      return NotificationModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  /// `POST /notifications` — center_head only (enforced server-side).
  /// Targets exactly one `user_id`; no broadcast capability exists.
  Future<NotificationModel> create(Map<String, dynamic> data) async {
    try {
      final res = await _api.post('/notifications', data: data);
      return NotificationModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }
}
