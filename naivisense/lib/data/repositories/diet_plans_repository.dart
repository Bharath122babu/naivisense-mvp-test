import 'package:dio/dio.dart';
import '../services/offline_sync_queue.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/diet_plan.dart';
import '../services/api_service.dart';
import '../services/error_handler_service.dart';

final dietPlansRepositoryProvider = Provider<DietPlansRepository>(
  (ref) => DietPlansRepository(ref.read(apiServiceProvider)),
);

class DietPlansRepository {
  final ApiService _api;

  DietPlansRepository(this._api);

  Future<DietPlanModel?> getActivePlan(String childId) async {
    try {
      final res = await _api.get(
        '/diet-plans/active',
        params: {'childId': childId},
      );

      return DietPlanModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      final ex = ErrorHandlerService.handle(e);

      if (ex.code == 'NOT_FOUND') {
        return null;
      }

      throw ex;
    }
  }

  Future<GeneratedDietPlan> generatePlan({required String childId}) async {
    try {
      final res = await _api.post('/diet-plans/$childId/ai-draft');

      final json = res.data as Map<String, dynamic>;
      return GeneratedDietPlan.fromJson(json);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  /// Diet-plan counterpart of `HomePlansRepository.getPendingDraft` — the
  /// newest un-approved AI draft for this child, if any.
  Future<GeneratedDietPlan?> getPendingDraft(String childId) async {
    try {
      final res = await _api.get(
        '/diet-plans/pending',
        params: {'childId': childId},
      );

      return GeneratedDietPlan.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      final ex = ErrorHandlerService.handle(e);

      if (ex.code == 'NOT_FOUND') {
        return null;
      }

      throw ex;
    }
  }

  Future<DietPlanModel> approvePlan({required String draftId}) async {
    try {
      final res = await _api.post('/diet-plans/drafts/$draftId/approve');

      return DietPlanModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<DietPlanModel> createPlan(Map<String, dynamic> data) async {
    try {
      final res = await _api.post('/diet-plans', data: data);

      return DietPlanModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<DietPlanModel> updateDraft({
    required String draftId,
    required String childId,
    required Map<String, dynamic> plan,
  }) async {
    try {
      final body = {'childId': childId, ...plan};
      final res = await _api.patch(
        '/diet-plans/drafts/$draftId/update',
        data: body,
      );

      final json = res.data as Map<String, dynamic>;
      return json['structured_content'] is Map
          ? GeneratedDietPlan.fromJson(json).plan
          : DietPlanModel.fromJson(json);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<void> logMeal({
    required String planId,
    required String mealId,
    required String childId,
    String notes = 'Completed',
    String? logDate,
  }) async {
    final day = logDate ?? DateTime.now().toIso8601String().split('T').first;
    try {
      await _api.post(
        '/diet-plans/$planId/meals/$mealId/log',
        data: {'notes': notes, 'status': 'completed', 'log_date': day},
      );
    } catch (e) {
      if (e is DioException && (e.type != DioExceptionType.badResponse || (e.response?.statusCode ?? 500) >= 500)) {
        await OfflineSyncQueue.instance.enqueueMeal(
          childId: childId,
          planId: planId,
          mealId: mealId,
          logDate: day,
          note: notes,
        );
        return;
      }
      throw ErrorHandlerService.handle(e);
    }
  }

  /// Diet-plan counterpart of `HomePlansRepository.getTaskLogsForPlan` —
  /// the plan's real, raw `MealLog` history, previously invisible to
  /// Centre Head. Keyed by plan id, same as the Home Plan equivalent.
  Future<List<MealLogEntry>> getMealLogsForPlan(String planId) async {
    try {
      final logs = <MealLogEntry>[];
      var offset = 0;
      while (true) {
        final response = await _api.get(
          '/diet-plans/$planId/meal-logs',
          params: {'offset': offset, 'limit': 200},
        );
        logs.addAll(
          ((response.data as List<dynamic>?) ?? const []).map(
            (e) => MealLogEntry.fromJson(e as Map<String, dynamic>),
          ),
        );
        final next = int.tryParse(
          response.headers.value('x-next-offset') ?? '',
        );
        if (next == null || next <= offset) return logs;
        offset = next;
      }
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }
}

/// Mirrors `HomeTaskLogEntry` (`home_plans_repository.dart`) — one raw
/// `MealLog` record.
class MealLogEntry {
  final String planId;
  final String mealId;
  final String status;
  final DateTime? loggedAt;
  final DateTime? logDate;

  const MealLogEntry({
    required this.planId,
    required this.mealId,
    this.status = 'approved',
    this.loggedAt,
    this.logDate,
  });

  factory MealLogEntry.fromJson(Map<String, dynamic> j) {
    return MealLogEntry(
      planId: j['diet_plan_id']?.toString() ?? '',
      mealId: j['meal_id']?.toString() ?? '',
      status: j['status']?.toString() ?? 'approved',
      logDate: DateTime.tryParse(j['log_date']?.toString() ?? ''),
      loggedAt: j['logged_at'] != null
          ? DateTime.tryParse(j['logged_at'].toString())?.toLocal()
          : null,
    );
  }
}
