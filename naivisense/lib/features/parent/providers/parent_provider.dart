import 'package:naivisense/data/services/resource_cache.dart';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/data/models/scheduled_session_model.dart';
import '../../../data/models/alert.dart';
import '../../../data/models/assessment.dart';
import '../../../data/models/child.dart';
import '../../../data/models/diet_plan.dart';
import '../../../data/models/goal.dart';
import '../../../data/models/home_plan.dart';
import '../../../data/models/review.dart';
import '../../../data/models/session.dart';
import '../../../data/repositories/alerts_repository.dart';
import '../../../data/repositories/assessments_repository.dart';
import '../../../data/repositories/children_repository.dart';
import '../../../data/services/error_handler_service.dart';
import '../../../data/repositories/diet_plans_repository.dart';
import '../../../data/repositories/goals_repository.dart';
import '../../../data/repositories/home_plans_repository.dart';
import '../../../data/repositories/reviews_repository.dart';
import '../../../data/repositories/sessions_repository.dart';
import '../../../data/repositories/videos_repository.dart';
import '../../../data/repositories/chatbot_repository.dart';
import '../../../data/repositories/payments_repository.dart';
import '../../../data/models/video_item.dart';
import '../../../data/models/chat_message.dart';
import '../../../data/models/payment.dart';

final parentTodayClockProvider = StreamProvider.autoDispose<DateTime>(
  (ref) => Stream<DateTime>.periodic(
    const Duration(minutes: 1),
    (_) => DateTime.now(),
  ),
);

final parentChildrenProvider = FutureProvider.autoDispose<List<ChildModel>>(
  (ref) => resourceRead(
    ref,
    resource: 'children',
    load: () => ref.read(childrenRepositoryProvider).getChildren(),
  ),
);

final parentActivePlanProvider = FutureProvider.autoDispose
    .family<HomePlanModel?, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'home_plan',
        childId: childId,
        load: () =>
            ref.read(homePlansRepositoryProvider).getActivePlan(childId),
      ),
    );

/// The child's clinical assessment (latest/previous/initial snapshots),
/// used by the Progress tab. `child_id` is unique per assessment doc, so
/// at most one result comes back from `getAssessments`.
final parentAssessmentProvider = FutureProvider.autoDispose
    .family<AssessmentModel?, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'assessments',
        childId: childId,
        load: () async {
          final list = await ref
              .read(assessmentsRepositoryProvider)
              .getAssessments(childId);
          return list.isNotEmpty ? list.first : null;
        },
      ),
    );

/// Previously-logged home-plan tasks for a child — used to restore
/// "Done" state on the Today tab after the app is reopened.
final parentTaskLogsProvider = FutureProvider.autoDispose
    .family<List<HomeTaskLogEntry>, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'home_logs',
        childId: childId,
        load: () =>
            ref.read(homePlansRepositoryProvider).getTaskLogs(childId: childId),
      ),
    );

final parentDietPlanProvider = FutureProvider.autoDispose
    .family<DietPlanModel?, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'diet_plan',
        childId: childId,
        load: () =>
            ref.read(dietPlansRepositoryProvider).getActivePlan(childId),
      ),
    );

final parentSessionsProvider = FutureProvider.autoDispose
    .family<List<SessionModel>, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'sessions',
        childId: childId,
        load: () =>
            ref.read(sessionsRepositoryProvider).getSessions(childId: childId),
      ),
    );

final parentPendingAttendanceProvider = FutureProvider.autoDispose
    .family<List<SessionModel>, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'sessions',
        childId: childId,
        load: () async {
          return ref
              .read(sessionsRepositoryProvider)
              .getPendingAttendanceSessions(childId: childId);
        },
      ),
    );

final parentUpcomingSessionsProvider = FutureProvider.autoDispose
    .family<List<SessionModel>, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'sessions',
        childId: childId,
        load: () async {
          return ref
              .read(sessionsRepositoryProvider)
              .getUpcomingSessions(childId: childId);
        },
      ),
    );

final parentScheduledSessionProvider = FutureProvider.autoDispose
    .family<List<ScheduledSessionModel>, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'sessions',
        childId: childId,
        load: () async {
          return ref
              .read(sessionsRepositoryProvider)
              .getScheduledSession(childId: childId);
        },
      ),
    );

final parentAlertsProvider = FutureProvider.autoDispose
    .family<List<AlertModel>, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'alerts',
        childId: childId,
        load: () => ref.read(alertsRepositoryProvider).getAlerts(childId),
      ),
    );

final parentGoalsProvider = FutureProvider.autoDispose
    .family<List<GoalModel>, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'goals',
        childId: childId,
        load: () =>
            ref.read(goalsRepositoryProvider).getGoals(childId: childId),
      ),
    );

final parentReviewsProvider = FutureProvider.autoDispose
    .family<List<ReviewModel>, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'reviews',
        childId: childId,
        load: () =>
            ref.read(reviewsRepositoryProvider).getReviews(childId: childId),
      ),
    );

final parentVideosProvider = FutureProvider.autoDispose
    .family<List<VideoItemModel>, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'videos',
        childId: childId,
        load: () =>
            ref.read(videosRepositoryProvider).getVideos(childId: childId),
      ),
    );

final parentPaymentsProvider = FutureProvider.autoDispose<List<PaymentModel>>(
  (ref) => resourceRead(
    ref,
    resource: 'payments',
    load: () => ref.read(paymentsRepositoryProvider).getPayments(),
  ),
);

final parentChatThreadProvider = FutureProvider.autoDispose<ChatThreadModel>(
  (ref) => resourceRead(
    ref,
    resource: 'chat',
    load: () => ref.read(chatbotRepositoryProvider).getOrCreateThread(),
  ),
);

final parentChatMessagesProvider = FutureProvider.autoDispose
    .family<List<ChatMessageModel>, String>(
      (ref, threadId) => resourceRead(
        ref,
        resource: 'chat',
        load: () => ref.read(chatbotRepositoryProvider).getMessages(threadId),
      ),
    );

class ChatSendState {
  final bool loading;
  final String? error;
  const ChatSendState({this.loading = false, this.error});
}

class ChatSendNotifier extends Notifier<ChatSendState> {
  @override
  ChatSendState build() => const ChatSendState();

  Future<ChatMessageModel?> send(String threadId, String message) async {
    state = const ChatSendState(loading: true);
    try {
      final msg = await ref
          .read(chatbotRepositoryProvider)
          .sendMessage(threadId, message);
      state = const ChatSendState();
      ref.invalidate(parentChatMessagesProvider(threadId));
      return msg;
    } catch (e) {
      state = ChatSendState(error: ErrorHandlerService.handle(e).message);
      return null;
    }
  }
}

final chatSendProvider = NotifierProvider<ChatSendNotifier, ChatSendState>(
  ChatSendNotifier.new,
);

class TaskLogState {
  final bool loading;
  final String? error;
  final bool success;
  const TaskLogState({this.loading = false, this.error, this.success = false});
  TaskLogState copyWith({bool? loading, String? error, bool? success}) =>
      TaskLogState(
        loading: loading ?? this.loading,
        error: error,
        success: success ?? this.success,
      );
}

class TaskLogNotifier extends Notifier<TaskLogState> {
  @override
  TaskLogState build() => const TaskLogState();

  Future<bool> logTask({
    required String planId,
    required String taskId,
    String note = 'Completed',
    String? childId,
  }) async {
    state = state.copyWith(loading: true, error: null);
    try {
      await ref
          .read(homePlansRepositoryProvider)
          .logTask(planId: planId, taskId: taskId, note: note, childId: childId);
      state = state.copyWith(loading: false, success: true);
      return true;
    } catch (e) {
      state = state.copyWith(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
      );
      return false;
    }
  }

  Future<bool> logMeal({
    required String planId,
    required String mealId,
    required String childId,
    String note = 'Completed',
    String? logDate,
  }) async {
    state = state.copyWith(loading: true, error: null);
    try {
      await ref.read(dietPlansRepositoryProvider).logMeal(
            planId: planId,
            mealId: mealId,
            childId: childId,
            notes: note,
            logDate: logDate,
          );
      state = state.copyWith(loading: false, success: true);
      return true;
    } catch (e) {
      state = state.copyWith(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
      );
      return false;
    }
  }

  /// Inverse of [logTask]. Callers refresh the stored task logs after success.
  Future<bool> unlogTask({
    required String planId,
    required String taskId,
  }) async {
    state = state.copyWith(loading: true, error: null);
    try {
      await ref
          .read(homePlansRepositoryProvider)
          .unlogTask(planId: planId, taskId: taskId);
      state = state.copyWith(loading: false, success: true);
      return true;
    } catch (e) {
      state = state.copyWith(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
      );
      return false;
    }
  }
}

final taskLogProvider = NotifierProvider<TaskLogNotifier, TaskLogState>(
  TaskLogNotifier.new,
);

class AlertState {
  final bool loading;
  final String? error;
  final bool success;
  const AlertState({this.loading = false, this.error, this.success = false});
  AlertState copyWith({bool? loading, String? error, bool? success}) =>
      AlertState(
        loading: loading ?? this.loading,
        error: error,
        success: success ?? this.success,
      );
}

class AlertNotifier extends Notifier<AlertState> {
  @override
  AlertState build() => const AlertState();

  Future<bool> submit(Map<String, dynamic> payload) async {
    state = state.copyWith(loading: true, error: null);
    try {
      await ref.read(alertsRepositoryProvider).createAlert(payload);
      state = state.copyWith(loading: false, success: true);
      ref.invalidate(parentAlertsProvider);
      return true;
    } catch (e) {
      state = state.copyWith(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
      );
      return false;
    }
  }
}

final alertProvider = NotifierProvider<AlertNotifier, AlertState>(
  AlertNotifier.new,
);

class VideoUploadState {
  final bool loading;
  final String? error;
  final bool success;

  const VideoUploadState({
    this.loading = false,
    this.error,
    this.success = false,
  });

  VideoUploadState copyWith({bool? loading, String? error, bool? success}) {
    return VideoUploadState(
      loading: loading ?? this.loading,
      error: error,
      success: success ?? this.success,
    );
  }
}

class VideoUploadNotifier extends Notifier<VideoUploadState> {
  @override
  VideoUploadState build() => const VideoUploadState();

  Future<bool> upload({
    required String childId,
    required String title,
    String? filePath,
    Uint8List? fileBytes,
    String? fileName,
    required String mimeType,
  }) async {
    state = state.copyWith(loading: true, error: null, success: false);
    try {
      await ref
          .read(videosRepositoryProvider)
          .uploadVideo(
            childId: childId,
            title: title,
            category: 'clinical_observation',

            filePath: filePath,
            fileBytes: fileBytes,
            fileName: fileName,

            mimeType: mimeType,
            visibility: 'internal',
          );

      state = state.copyWith(loading: false, success: true);

      ref.invalidate(parentVideosProvider(childId));

      return true;
    } catch (e) {
      state = state.copyWith(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
      );
      return false;
    }
  }
}

final videoUploadProvider =
    NotifierProvider<VideoUploadNotifier, VideoUploadState>(
      VideoUploadNotifier.new,
    );
