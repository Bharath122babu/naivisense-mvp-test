import 'package:naivisense/data/services/resource_cache.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/models/alert.dart';
import '../../../data/models/child.dart';
import '../../../data/models/diet_plan.dart';
import '../../../data/models/home_plan.dart';
import '../../../data/models/session.dart';
import '../../../data/models/therapist_overview.dart';
import '../../../data/models/user.dart';
import '../../../data/repositories/alerts_repository.dart';
import '../../../data/repositories/children_repository.dart';
import '../../../data/repositories/diet_plans_repository.dart';
import '../../../data/repositories/home_plans_repository.dart';
import '../../../data/repositories/payments_repository.dart';
import '../../../data/repositories/sessions_repository.dart';
import '../../../data/repositories/users_repository.dart';
import '../../../data/repositories/verification_repository.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/error_handler_service.dart';

final centerChildrenProvider = FutureProvider.autoDispose<List<ChildModel>>(
  (ref) => resourceRead(
    ref,
    resource: 'children',
    load: () async {
      final repo = ref.read(childrenRepositoryProvider);
      final result = await repo.getChildren();
      return result;
    },
  ),
);

final therapistsOverviewProvider =
    FutureProvider.autoDispose<List<TherapistOverview>>(
      (ref) => resourceRead(
        ref,
        resource: 'accounts',
        load: () async {
          try {
            final api = ref.read(apiServiceProvider);
            final res = await api.get<List<dynamic>>(
              '/users/therapists-overview',
            );
            final list = res.data ?? [];
            return list
                .map(
                  (e) => TherapistOverview.fromJson(e as Map<String, dynamic>),
                )
                .toList();
          } catch (e) {
            throw ErrorHandlerService.handle(e);
          }
        },
      ),
    );

final adminChildSessionsProvider = FutureProvider.autoDispose
    .family<List<SessionModel>, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'sessions',
        childId: childId,
        load: () =>
            ref.read(sessionsRepositoryProvider).getSessions(childId: childId),
      ),
    );

final adminChildPlanProvider = FutureProvider.autoDispose
    .family<HomePlanModel?, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'home_plan',
        childId: childId,
        load: () =>
            ref.read(homePlansRepositoryProvider).getActivePlan(childId),
      ),
    );

/// Per-task completion logs for one home plan — keyed by **plan id**, not
/// child id, since a plan already belongs to exactly one child and the
/// backend route itself is plan-scoped (`/home-plans/:id/task-logs`).
/// Feeds `task_progress.dart`'s per-task streak/today-status computation
/// in the redesigned `ActivePlanSection`; only ever watched once the
/// plan itself has loaded and its id is known.
final adminChildTaskLogsProvider = FutureProvider.autoDispose
    .family<List<HomeTaskLogEntry>, String>(
      (ref, planId) => resourceRead(
        ref,
        resource: 'home_logs',
        load: () =>
            ref.read(homePlansRepositoryProvider).getTaskLogsForPlan(planId),
      ),
    );

final adminChildDietPlanProvider = FutureProvider.autoDispose
    .family<DietPlanModel?, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'diet_plan',
        childId: childId,
        load: () =>
            ref.read(dietPlansRepositoryProvider).getActivePlan(childId),
      ),
    );

/// Per-meal completion logs for one diet plan — keyed by **plan id**,
/// exact same reasoning as `adminChildTaskLogsProvider`. Feeds
/// `meal_progress.dart`'s per-meal streak/today-status computation in the
/// redesigned `DietPlanSection`.
final adminChildMealLogsProvider = FutureProvider.autoDispose
    .family<List<MealLogEntry>, String>(
      (ref, planId) => resourceRead(
        ref,
        resource: 'meal_logs',
        load: () =>
            ref.read(dietPlansRepositoryProvider).getMealLogsForPlan(planId),
      ),
    );

final adminChildAlertsProvider = FutureProvider.autoDispose
    .family<List<AlertModel>, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'alerts',
        childId: childId,
        load: () => ref.read(alertsRepositoryProvider).getAlerts(childId),
      ),
    );

final allParentsProvider = FutureProvider.autoDispose<List<UserModel>>(
  (ref) => resourceRead(
    ref,
    resource: 'accounts',
    load: () async {
      try {
        final api = ref.read(apiServiceProvider);
        final res = await api.get<List<dynamic>>(
          '/users/staff',
          params: {'role': 'parent'},
        );
        final list = res.data ?? [];
        return list
            .map((e) => UserModel.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (e) {
        throw ErrorHandlerService.handle(e);
      }
    },
  ),
);

final adminUserProvider = FutureProvider.autoDispose.family<UserModel, String>(
  (ref, userId) => resourceRead(
    ref,
    resource: 'accounts',
    load: () async {
      try {
        final api = ref.read(apiServiceProvider);
        final res = await api.get('/users/$userId');
        return UserModel.fromJson(res.data as Map<String, dynamic>);
      } catch (e) {
        throw ErrorHandlerService.handle(e);
      }
    },
  ),
);

/// Dashboard-only: the same `GET /payments/summary` call `PaymentsScreen`
/// already makes privately (`_summaryProvider` there) — a separate public
/// provider here since a private, file-scoped provider can't be reused
/// across screens. No new backend/repository code, same endpoint.
final centerPaymentsSummaryProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>(
      (ref) => resourceRead(
        ref,
        resource: 'payments',
        load: () => ref.read(paymentsRepositoryProvider).getSummary(),
      ),
    );

/// Dashboard-only: same `GET /verification/pending` call already used by
/// Therapist Home's own `therapistPendingVerificationsProvider` — the
/// backend scopes the result by the caller's role server-side (a center
/// head gets every pending item at the centre, a therapist only their own
/// caseload's), so this is the same repository call under a
/// Center-Head-scoped provider name, not a new endpoint or a copy of the
/// therapist-owned provider.
final centerPendingVerificationsProvider =
    FutureProvider.autoDispose<List<VerificationItem>>(
      (ref) => resourceRead(
        ref,
        resource: 'verifications',
        load: () => ref.read(verificationRepositoryProvider).getPending(),
      ),
    );

/// Manage Enrollments' Recycle Bin — the 3 soft-deleted rosters,
/// independently invalidatable so restoring one type doesn't have to
/// refetch the other two.
final deletedChildrenProvider = FutureProvider.autoDispose<List<ChildModel>>(
  (ref) => resourceRead(
    ref,
    resource: 'children',
    load: () => ref.read(childrenRepositoryProvider).getDeletedChildren(),
  ),
);

final deletedTherapistsProvider = FutureProvider.autoDispose<List<UserModel>>(
  (ref) => resourceRead(
    ref,
    resource: 'accounts',
    load: () => ref.read(usersRepositoryProvider).getDeletedUsers('therapist'),
  ),
);

final deletedParentsProvider = FutureProvider.autoDispose<List<UserModel>>(
  (ref) => resourceRead(
    ref,
    resource: 'accounts',
    load: () => ref.read(usersRepositoryProvider).getDeletedUsers('parent'),
  ),
);
