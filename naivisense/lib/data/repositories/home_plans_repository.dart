import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/plan_schedule.dart';
import '../services/api_service.dart';
import '../services/error_handler_service.dart';
import '../models/home_plan.dart';

final homePlansRepositoryProvider = Provider<HomePlansRepository>(
  (ref) => HomePlansRepository(ref.read(apiServiceProvider)),
);

class HomePlansRepository {
  final ApiService _api;

  HomePlansRepository(this._api);

  Future<HomePlanModel?> getActivePlan(String childId) async {
    try {
      final res = await _api.get(
        '/home-plans/active',
        params: {'childId': childId},
      );

      return HomePlanModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      final ex = ErrorHandlerService.handle(e);

      if (ex.code == 'NOT_FOUND') {
        return null;
      }

      throw ex;
    }
  }

  Future<HomePlanModel> createPlan(Map<String, dynamic> data) async {
    try {
      final res = await _api.post('/home-plans', data: data);

      return HomePlanModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<AiHomePlanDraftModel> generateDraft(String childId) async {
    try {
      final res = await _api.post('/home-plans/$childId/ai-draft');

      return AiHomePlanDraftModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<AiHomePlanDraftModel> updateDraft({
    required String draftId,
    required Map<String, dynamic> plan,
  }) async {
    try {
      final res = await _api.patch(
        '/home-plans/drafts/$draftId',
        data: {
          'structured_content': {...plan}..remove('expected_edit_version'),
          if (plan['expected_edit_version'] != null)
            'expected_edit_version': plan['expected_edit_version'],
        },
      );

      return AiHomePlanDraftModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<HomePlanModel> approveDraft(String draftId) async {
    try {
      final res = await _api.post('/home-plans/drafts/$draftId/approve');

      return HomePlanModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<HomePlanModel> updatePlan({
    required String planId,
    required Map<String, dynamic> plan,
  }) async {
    try {
      final res = await _api.patch('/home-plans/$planId', data: plan);

      return HomePlanModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<void> logTask({
    required String planId,
    required String taskId,
    String note = 'Completed',
  }) async {
    try {
      final form = FormData.fromMap({'note': note});

      await _api.postForm('/home-plans/$planId/tasks/$taskId/log', form);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  /// Inverse of [logTask] — removes the parent's own completion record via
  /// the same task-log endpoint (DELETE instead of POST), rather than a
  /// separate "undone" state.
  Future<void> unlogTask({
    required String planId,
    required String taskId,
  }) async {
    try {
      await _api.delete('/home-plans/$planId/tasks/$taskId/log');
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  /// Previously-logged home-plan tasks for a child, used to restore
  /// "Done" state when the Today tab is reopened. Backed by the existing
  /// `HomeTaskLog` records via the parent homework endpoint — no new
  /// backend route required.
  Future<List<HomeTaskLogEntry>> getTaskLogs({required String childId}) async {
    try {
      return await _allLogs('/parent/child/$childId/homework');
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  /// Same underlying `HomeTaskLog` records as [getTaskLogs], but for
  /// Centre Head (and any other non-parent viewer with real access to
  /// this plan) — the parent homework endpoint above is hard-restricted
  /// to the owning parent, so this hits the new access-checked
  /// `/home-plans/:id/task-logs` route instead. Scoped by plan id, not
  /// child id, since a plan already belongs to exactly one child.
  Future<List<HomeTaskLogEntry>> getTaskLogsForPlan(String planId) async {
    try {
      return await _allLogs('/home-plans/$planId/task-logs');
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<List<HomeTaskLogEntry>> _allLogs(String path) async {
    final logs = <HomeTaskLogEntry>[];
    var offset = 0;
    while (true) {
      final response = await _api.get(
        path,
        params: {'offset': offset, 'limit': 200},
      );
      logs.addAll(
        ((response.data as List<dynamic>?) ?? const []).map(
          (e) => HomeTaskLogEntry.fromJson(e as Map<String, dynamic>),
        ),
      );
      final next = int.tryParse(response.headers.value('x-next-offset') ?? '');
      if (next == null || next <= offset) return logs;
      offset = next;
    }
  }
}

/// One logged home-plan task, as returned by both
/// `GET /parent/child/:childId/homework` (Parent) and
/// `GET /home-plans/:id/task-logs` (Centre Head/therapist) — the same
/// underlying `HomeTaskLog` documents either way. `status`/`loggedAt`
/// are additive fields (Parent's existing planId/taskId-only usage is
/// unaffected); Centre Head's per-task progress (`task_progress.dart`)
/// is what actually needs them.
class HomeTaskLogEntry {
  final String planId;
  final String taskId;
  final String status;
  final DateTime? loggedAt;
  final DateTime? logDate;

  const HomeTaskLogEntry({
    required this.planId,
    required this.taskId,
    this.status = 'approved',
    this.loggedAt,
    this.logDate,
  });

  factory HomeTaskLogEntry.fromJson(Map<String, dynamic> j) {
    return HomeTaskLogEntry(
      planId: j['home_plan_id']?.toString() ?? '',
      taskId: j['task_id']?.toString() ?? '',
      status: j['status']?.toString() ?? 'approved',
      logDate: DateTime.tryParse(j['log_date']?.toString() ?? ''),
      loggedAt: j['logged_at'] != null
          ? DateTime.tryParse(j['logged_at'].toString())?.toLocal()
          : null,
    );
  }
}

class AiHomePlanDraftModel {
  final String id;
  final String childId;
  final String status;
  final Map<String, dynamic> structuredContent;

  const AiHomePlanDraftModel({
    required this.id,
    required this.childId,
    required this.status,
    required this.structuredContent,
  });

  factory AiHomePlanDraftModel.fromJson(Map<String, dynamic> j) {
    return AiHomePlanDraftModel(
      id: j['_id'] as String? ?? '',
      childId: j['child_id'] as String? ?? '',
      status: j['status'] as String? ?? 'pending',
      structuredContent:
          (j['structured_content'] as Map<String, dynamic>?) ?? {},
    );
  }
}

/// A completion applies to its centre calendar day (or its flexible week).
bool taskLoggedForPeriod(
  HomePlanTask task,
  Iterable<HomeTaskLogEntry> logs,
  DateTime now,
) {
  final flexibleWeek = isFlexibleWeekly(task.frequency, task.daysOfWeek);
  return logs.any((log) {
    final day = log.logDate ?? log.loggedAt;
    if (day == null || log.taskId != task.taskId || log.status == 'rejected') {
      return false;
    }
    return samePlanOccurrence(day, now, flexibleWeek: flexibleWeek);
  });
}

String? taskReviewForPeriod(
  HomePlanTask task,
  Iterable<HomeTaskLogEntry> logs,
  DateTime now,
) {
  final flexibleWeek = isFlexibleWeekly(task.frequency, task.daysOfWeek);
  for (final log in logs) {
    final day = log.logDate ?? log.loggedAt;
    if (day != null &&
        log.taskId == task.taskId &&
        samePlanOccurrence(day, now, flexibleWeek: flexibleWeek))
      return log.status;
  }
  return null;
}

List<({HomePlanTask task, bool logged, String? reviewStatus})> tasksForToday(
  HomePlanModel plan,
  Iterable<HomeTaskLogEntry> logs,
) {
  if (!plan.isCurrent) return [];
  final today = plan.centerNow;
  final planLogs = logs.where((log) => log.planId == plan.id).toList();
  final entries = <({HomePlanTask task, bool logged, String? reviewStatus})>[];
  for (final task in plan.tasks) {
    final logged = taskLoggedForPeriod(task, planLogs, today);
    if (logged || isPlanItemScheduled(task.frequency, task.daysOfWeek, today)) {
      entries.add((
        task: task,
        logged: logged,
        reviewStatus: taskReviewForPeriod(task, planLogs, today),
      ));
    }
  }
  return entries;
}
