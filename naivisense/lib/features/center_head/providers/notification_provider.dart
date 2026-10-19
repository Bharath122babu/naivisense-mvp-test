import 'package:naivisense/data/services/resource_cache.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/notification.dart';
import '../../../data/repositories/notifications_repository.dart';
import '../../../data/services/error_handler_service.dart';

/// `GET /notifications` — the caller's own inbox (server-scoped, no
/// filter params exist).
final notificationsListProvider =
    FutureProvider.autoDispose<List<NotificationModel>>(
      (ref) => resourceRead(
        ref,
        resource: 'notifications',
        load: () =>
            ref.read(notificationsRepositoryProvider).getNotifications(),
      ),
    );

class ComposeNotificationState {
  final bool loading;
  final String? error;
  final bool success;
  const ComposeNotificationState({this.loading = false, this.error, this.success = false});
  ComposeNotificationState copyWith({bool? loading, String? error, bool? success}) =>
      ComposeNotificationState(
        loading: loading ?? this.loading,
        error: error,
        success: success ?? this.success,
      );
}

/// First UI entry point for `POST /notifications` (center_head-only,
/// already implemented and correct server-side — no backend change).
/// Mirrors `RecordPaymentNotifier`'s exact shape
/// (`payment_provider.dart`).
class ComposeNotificationNotifier extends Notifier<ComposeNotificationState> {
  @override
  ComposeNotificationState build() => const ComposeNotificationState();

  Future<bool> submit(Map<String, dynamic> data) async {
    state = state.copyWith(loading: true, error: null);
    try {
      await ref.read(notificationsRepositoryProvider).create(data);
      // A center_head can only ever list their own notifications
      // (server-scoped to user_id: user.sub) — a notification sent to a
      // parent/therapist never appears in this list, so there is
      // nothing of the sender's own inbox to invalidate here.
      state = state.copyWith(loading: false, success: true);
      return true;
    } catch (e) {
      state = state.copyWith(loading: false, error: ErrorHandlerService.handle(e).message);
      return false;
    }
  }
}

final composeNotificationProvider =
    NotifierProvider<ComposeNotificationNotifier, ComposeNotificationState>(
  ComposeNotificationNotifier.new,
);
