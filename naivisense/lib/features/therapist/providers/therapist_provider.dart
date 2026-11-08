import 'package:naivisense/data/services/resource_cache.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/data/models/editable_home_plan.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import '../../../data/models/child.dart';
import '../../../data/models/diet_plan.dart';
import '../../../data/models/home_plan.dart';
import '../../../data/models/session.dart';
import '../../../data/models/goal.dart';
import '../../../data/models/review.dart';
import '../../../data/models/ai_draft.dart';
import '../../../data/repositories/children_repository.dart';
import '../../../data/repositories/diet_plans_repository.dart';
import '../../../data/repositories/sessions_repository.dart';
import '../../../data/repositories/verification_repository.dart';
import '../../../data/repositories/goals_repository.dart';
import '../../../data/repositories/reviews_repository.dart';
import '../../../data/repositories/videos_repository.dart';
import '../../../data/repositories/ai_repository.dart';
import '../../../data/models/video_item.dart';

final therapistChildrenProvider = FutureProvider.autoDispose<List<ChildModel>>(
  (ref) => resourceRead(
    ref,
    resource: 'children',
    load: () => ref.read(childrenRepositoryProvider).getChildren(),
  ),
);

final therapistChildSessionsProvider = FutureProvider.autoDispose
    .family<List<SessionModel>, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'sessions',
        childId: childId,
        load: () =>
            ref.read(sessionsRepositoryProvider).getSessions(childId: childId),
      ),
    );

final therapistChildPlanProvider = FutureProvider.autoDispose
    .family<HomePlanModel?, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'home_plan',
        childId: childId,
        load: () =>
            ref.read(homePlansRepositoryProvider).getActivePlan(childId),
      ),
    );

final therapistChildDietPlanProvider = FutureProvider.autoDispose
    .family<DietPlanModel?, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'diet_plan',
        childId: childId,
        load: () =>
            ref.read(dietPlansRepositoryProvider).getActivePlan(childId),
      ),
    );

/// The newest un-approved AI draft for this child (Home/Diet Plan), if
/// any — recovered from the backend so a generated-but-never-approved
/// plan is still visible after navigating away or restarting the app,
/// rather than only within the in-memory session that generated it.
final therapistChildPendingHomePlanDraftProvider = FutureProvider.autoDispose
    .family<AiDraftModel?, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'drafts',
        childId: childId,
        load: () =>
            ref.read(homePlansRepositoryProvider).getPendingDraft(childId),
      ),
    );

final therapistChildPendingDietPlanDraftProvider = FutureProvider.autoDispose
    .family<GeneratedDietPlan?, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'drafts',
        childId: childId,
        load: () =>
            ref.read(dietPlansRepositoryProvider).getPendingDraft(childId),
      ),
    );

final therapistSessionsProvider =
    FutureProvider.autoDispose<List<SessionModel>>(
      (ref) => resourceRead(
        ref,
        resource: 'sessions',
        load: () => ref.read(sessionsRepositoryProvider).getUpcoming(),
      ),
    );

final therapistChildNextSessionProvider = FutureProvider.autoDispose
    .family<SessionModel?, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'sessions',
        childId: childId,
        load: () => ref
            .read(sessionsRepositoryProvider)
            .getNextSession(childId: childId),
      ),
    );

final therapistSessionNotesProvider = FutureProvider.autoDispose
    .family<SessionNotes?, String>(
      (ref, sessionId) => resourceRead(
        ref,
        resource: 'sessions',
        load: () async {
          return ref
              .read(sessionsRepositoryProvider)
              .getSessionNotes(sessionId);
        },
      ),
    );

final parentSessionNotesProvider = FutureProvider.autoDispose
    .family<SessionNotes?, String>(
      (ref, sessionId) => resourceRead(
        ref,
        resource: 'sessions',
        load: () async {
          return ref
              .read(sessionsRepositoryProvider)
              .getSessionNotes(sessionId);
        },
      ),
    );

final therapistChildGoalsProvider = FutureProvider.autoDispose
    .family<List<GoalModel>, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'goals',
        childId: childId,
        load: () =>
            ref.read(goalsRepositoryProvider).getGoals(childId: childId),
      ),
    );

final therapistChildReviewsProvider = FutureProvider.autoDispose
    .family<List<ReviewModel>, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'reviews',
        childId: childId,
        load: () =>
            ref.read(reviewsRepositoryProvider).getReviews(childId: childId),
      ),
    );

final therapistChildVideosProvider = FutureProvider.autoDispose
    .family<List<VideoItemModel>, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'videos',
        childId: childId,
        load: () =>
            ref.read(videosRepositoryProvider).getVideos(childId: childId),
      ),
    );

final therapistAiDraftsProvider = FutureProvider.autoDispose
    .family<List<AiDraftModel>, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'drafts',
        childId: childId,
        load: () => ref.read(aiRepositoryProvider).listDrafts(childId),
      ),
    );

final therapistPendingVerificationsProvider =
    FutureProvider.autoDispose<List<VerificationItem>>(
      (ref) => resourceRead(
        ref,
        resource: 'verifications',
        load: () => ref.read(verificationRepositoryProvider).getPending(),
      ),
    );

class AiGenerateState {
  final bool loading;
  final String? error;
  final AiDraftModel? draft;

  const AiGenerateState({this.loading = false, this.error, this.draft});
}

class DietPlanState {
  final bool loading;
  final String? error;
  final bool approved;
  final bool showApproveButton;
  final GeneratedDietPlan? plan;

  const DietPlanState({
    this.loading = false,
    this.error,
    this.approved = false,
    this.showApproveButton = false,
    this.plan,
  });

  DietPlanState copyWith({
    bool? loading,
    String? error,
    bool? approved,
    bool? showApproveButton,
    GeneratedDietPlan? plan,
    bool clearError = false,
    bool clearPlan = false,
  }) {
    return DietPlanState(
      loading: loading ?? this.loading,
      error: clearError ? null : (error ?? this.error),
      approved: approved ?? this.approved,
      showApproveButton: showApproveButton ?? this.showApproveButton,
      plan: clearPlan ? null : (plan ?? this.plan),
    );
  }
}

class AiGenerateNotifier extends Notifier<AiGenerateState> {
  @override
  AiGenerateState build() => const AiGenerateState();

  Future<void> generate(String childId, String type) async {
    if (state.loading) return;
    state = const AiGenerateState(loading: true);
    try {
      final repo = ref.read(aiRepositoryProvider);
      final AiDraftModel draft;
      switch (type) {
        case 'therapy_plan':
          draft = await repo.generateTherapyPlan(childId);
          break;
        case 'home_plan':
          draft = await repo.generateHomePlan(childId);
          break;
        case 'reinforcement_activities':
          draft = await repo.generateReinforcementActivities(childId);
          break;
        case 'insights':
          draft = await repo.generateInsights(childId);
          break;
        default:
          draft = await repo.generateTherapyPlan(childId);
      }
      state = AiGenerateState(draft: draft);
      ref.invalidate(therapistAiDraftsProvider(childId));
    } catch (e) {
      state = AiGenerateState(error: ErrorHandlerService.handle(e).message);
    }
  }
}

class DietPlanNotifier extends Notifier<DietPlanState> {
  @override
  DietPlanState build() {
    return const DietPlanState();
  }

  Future<void> generate(String childId) async {
    state = state.copyWith(
      loading: true,
      approved: false,
      showApproveButton: true,
      clearError: true,
      clearPlan: true,
    );

    try {
      final generatedPlan = await ref
          .read(dietPlansRepositoryProvider)
          .generatePlan(childId: childId);

      state = state.copyWith(
        loading: false,
        approved: false,
        showApproveButton: true,
        plan: generatedPlan,
      );
    } catch (e) {
      state = DietPlanState(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
      );
    }
  }

  void updatePlan(DietPlanModel updatedPlan) {
    final current = state.plan;

    if (current == null) {
      return;
    }

    state = state.copyWith(
      plan: GeneratedDietPlan(draftId: current.draftId, plan: updatedPlan),
    );
  }

  /// Bootstraps `state.plan` from a plan/draftId pair that didn't come
  /// from this session's own [generate] call — an approved plan loaded
  /// fresh (no prior in-session generation) about to be edited, or a
  /// pending draft recovered via `getPendingDraft` about to be approved.
  /// [updatePlan]/[updateDraft]/[approve] all read from `state.plan`
  /// first, so without this they silently no-op for anything that didn't
  /// originate from [generate] in the current session.
  void seedForEditing(DietPlanModel plan, String draftId) {
    state = state.copyWith(
      plan: GeneratedDietPlan(draftId: draftId, plan: plan),
      clearError: true,
    );
  }

  Future<bool> updateDraft(String draftId, String childId) async {
    final currentPlan = state.plan?.plan;

    if (currentPlan == null) {
      return false;
    }

    state = state.copyWith(loading: true, clearError: true);

    try {
      final body = currentPlan.toJson();

      await ref
          .read(dietPlansRepositoryProvider)
          .updateDraft(draftId: draftId, plan: body, childId: childId);

      state = state.copyWith(
        loading: false,
        approved: false,
        showApproveButton: true,
        clearError: true,
      );

      ref.invalidate(therapistChildDietPlanProvider(childId));

      return true;
    } catch (e) {
      state = state.copyWith(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
      );

      return false;
    }
  }

  Future<bool> approve(String draftId, String childId) async {
    final current = state.plan;

    if (current == null) {
      return false;
    }

    state = state.copyWith(loading: true, clearError: true);

    try {
      final saved = await ref
          .read(dietPlansRepositoryProvider)
          .approvePlan(draftId: draftId);

      state = state.copyWith(
        loading: false,
        approved: true,
        showApproveButton: false,
        plan: GeneratedDietPlan(draftId: current.draftId, plan: saved),
        clearError: true,
      );

      ref.invalidate(therapistChildDietPlanProvider(childId));

      return true;
    } catch (e) {
      state = state.copyWith(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
      );

      return false;
    }
  }

  void clear() {
    state = const DietPlanState();
  }
}

final aiGenerateProvider =
    NotifierProvider<AiGenerateNotifier, AiGenerateState>(
      AiGenerateNotifier.new,
    );

final dietPlanProvider = NotifierProvider<DietPlanNotifier, DietPlanState>(
  DietPlanNotifier.new,
);

class SessionNotesState {
  final String? recurrenceWarning;
  final bool loading;
  final String? error;
  final bool success;

  const SessionNotesState({
    this.recurrenceWarning,
    this.loading = false,
    this.error,
    this.success = false,
  });
}

class SessionNotesNotifier extends Notifier<SessionNotesState> {
  @override
  SessionNotesState build() => const SessionNotesState();

  Future<void> submit(String sessionId, Map<String, dynamic> notes) async {
    state = const SessionNotesState(loading: true);
    try {
      final saved = await ref
          .read(sessionsRepositoryProvider)
          .submitNotes(sessionId, notes);
      state = SessionNotesState(
        success: true,
        recurrenceWarning: saved.recurrence?.warning,
      );
      ref.invalidate(therapistSessionNotesProvider(sessionId));
    } catch (e) {
      state = SessionNotesState(error: ErrorHandlerService.handle(e).message);
    }
  }

  Future<void> update(String sessionId, Map<String, dynamic> notes) async {
    state = const SessionNotesState(loading: true);
    try {
      final saved = await ref
          .read(sessionsRepositoryProvider)
          .updateNotes(sessionId, notes);
      state = SessionNotesState(
        success: true,
        recurrenceWarning: saved.recurrence?.warning,
      );
      ref.invalidate(therapistSessionNotesProvider(sessionId));
    } catch (e) {
      state = SessionNotesState(error: ErrorHandlerService.handle(e).message);
    }
  }
}

final sessionNotesProvider =
    NotifierProvider<SessionNotesNotifier, SessionNotesState>(
      SessionNotesNotifier.new,
    );

class CreateSessionState {
  final bool loading;
  final String? error;
  final bool success;
  const CreateSessionState({
    this.loading = false,
    this.error,
    this.success = false,
  });

  CreateSessionState copyWith({bool? loading, String? error, bool? success}) =>
      CreateSessionState(
        loading: loading ?? this.loading,
        error: error,
        success: success ?? this.success,
      );
}

class CreateSessionNotifier extends Notifier<CreateSessionState> {
  @override
  CreateSessionState build() => const CreateSessionState();

  Future<bool> submit(Map<String, dynamic> payload) async {
    state = state.copyWith(loading: true);

    try {
      await ref.read(sessionsRepositoryProvider).createSession(payload);
      ref.invalidate(therapistSessionsProvider);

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

final createSessionProvider =
    NotifierProvider<CreateSessionNotifier, CreateSessionState>(
      CreateSessionNotifier.new,
    );

class EditSessionState {
  final bool loading;
  final String? error;
  final bool success;

  const EditSessionState({
    this.loading = false,
    this.error,
    this.success = false,
  });

  EditSessionState copyWith({bool? loading, String? error, bool? success}) {
    return EditSessionState(
      loading: loading ?? this.loading,
      error: error,
      success: success ?? this.success,
    );
  }
}

class EditSessionNotifier extends Notifier<EditSessionState> {
  @override
  EditSessionState build() => const EditSessionState();

  Future<bool> update(String sessionId, Map<String, dynamic> payload) async {
    state = state.copyWith(loading: true, error: null);

    try {
      await ref
          .read(sessionsRepositoryProvider)
          .updateSession(sessionId, payload);

      // Refresh all session-related providers
      ref.invalidate(therapistSessionsProvider);
      ref.invalidate(therapistChildrenProvider);

      // Refresh the edited child's data
      final childId = payload['child_id'] as String?;
      if (childId != null) {
        ref.invalidate(therapistChildSessionsProvider(childId));
        ref.invalidate(therapistChildNextSessionProvider(childId));
      }

      state = state.copyWith(loading: false, success: true);

      return true;
    } on UnimplementedError {
      state = state.copyWith(
        loading: false,
        error: 'Editing sessions is not available yet.',
      );
      return false;
    } catch (e) {
      state = state.copyWith(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
      );
      return false;
    }
  }
}

final editSessionProvider =
    NotifierProvider<EditSessionNotifier, EditSessionState>(
      EditSessionNotifier.new,
    );


class HomePlanState {
  final bool loading;
  final HomePlanModel? plan;
  final String? draftId;
  final bool approved;
  final String? error;

  const HomePlanState({
    this.loading = false,
    this.plan,
    this.draftId,
    this.approved = false,
    this.error,
  });

  HomePlanState copyWith({
    bool? loading,
    HomePlanModel? plan,
    String? draftId,
    bool? approved,
    String? error,
    bool clearError = false,
  }) {
    return HomePlanState(
      loading: loading ?? this.loading,
      plan: plan ?? this.plan,
      draftId: draftId ?? this.draftId,
      approved: approved ?? this.approved,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

final homePlanProvider = StateNotifierProvider<HomePlanNotifier, HomePlanState>(
  (ref) {
    return HomePlanNotifier(ref.read(homePlansRepositoryProvider));
  },
);

class HomePlanNotifier extends StateNotifier<HomePlanState> {
  final HomePlansRepository _repository;

  HomePlanNotifier(this._repository) : super(const HomePlanState());

  Future<bool> generate(String childId) async {
    state = state.copyWith(loading: true, clearError: true);

    try {
      final draft = await _repository.generateDraft(childId);
      final structuredContent = draft.structuredContent;

      if (structuredContent == null) {
        throw const AppException(
          'The generated plan was incomplete. Please generate it again.',
          code: 'INVALID_RESPONSE',
        );
      }

      final editablePlan = EditableHomePlanModel.fromJson(structuredContent);

      state = HomePlanState(
        loading: false,
        plan: editablePlan.toModel(),
        draftId: draft.id,
        approved: false,
        error: null,
      );

      return true;
    } catch (e) {
      state = state.copyWith(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
      );

      return false;
    }
  }

  Future<bool> updateDraft(String draftId, EditableHomePlanModel plan) async {
    state = state.copyWith(loading: true, clearError: true);

    try {
      final updatedDraft = await _repository.updateDraft(
        draftId,
        plan.toJson(),
      );

      final structuredContent = updatedDraft.structuredContent;

      if (structuredContent != null) {
        final updatedPlan = EditableHomePlanModel.fromJson(structuredContent);

        state = HomePlanState(
          loading: false,
          plan: updatedPlan.toModel(),
          draftId: draftId,
          approved: false,
          error: null,
        );
      } else {
        state = state.copyWith(
          loading: false,
          draftId: draftId,
          clearError: true,
        );
      }

      return true;
    } catch (e) {
      state = state.copyWith(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
      );

      return false;
    }
  }

  Future<bool> approve(String draftId, String childId) async {
    state = state.copyWith(loading: true, clearError: true);

    try {
      final approvedPlan = await _repository.approveDraft(draftId);

      state = HomePlanState(
        loading: false,
        plan: approvedPlan,
        draftId: draftId,
        approved: true,
        error: null,
      );

      return true;
    } catch (e) {
      state = state.copyWith(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
      );

      return false;
    }
  }

  /// Saves edits made to an already-approved plan (the Edit → modify →
  /// Save step of the lifecycle) — distinct from [generate]/[approve],
  /// which drive the initial draft/approval cycle. Returns the updated
  /// plan on success so the caller can exit edit mode and refresh the
  /// read-only view; returns `null` on failure (with `state.error` set)
  /// so the caller can stay in edit mode and show the error, per the
  /// "never pretend changes were saved" requirement.
  Future<HomePlanModel?> saveApprovedPlanEdits(
    String draftId,
    EditableHomePlanModel plan,
  ) async {
    state = state.copyWith(loading: true, clearError: true);

    try {
      final updated = await _repository.updateApprovedPlan(
        draftId,
        plan.toJson(),
      );

      state = state.copyWith(loading: false, clearError: true);

      return updated;
    } catch (e) {
      state = state.copyWith(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
      );

      return null;
    }
  }

  void updatePlan(HomePlanModel plan) {
    state = state.copyWith(plan: plan, clearError: true);
  }

  void clear() {
    state = const HomePlanState();
  }
}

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

  Future<AiDraftModel> generateDraft(String childId) async {
    try {
      final res = await _api.post('/home-plans/$childId/ai-draft');

      return AiDraftModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<AiDraftModel> updateDraft(
    String draftId,
    Map<String, dynamic> data,
  ) async {
    try {
      final res = await _api.patch('/home-plans/drafts/$draftId', data: data);

      return AiDraftModel.fromJson(res.data as Map<String, dynamic>);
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

  /// Saves edits to an ALREADY-APPROVED plan. Uses the same
  /// `PATCH /home-plans/drafts/:draftId` endpoint as [updateDraft] — the
  /// backend branches on the draft's own `status` and, since it's
  /// `'approved'` here, returns the updated `HomePlanModel` itself (not a
  /// draft) — so the response is parsed as `HomePlanModel`, not
  /// `AiDraftModel`. [updateDraft] above stays as-is for the (now dead in
  /// this app's UI, but still real) pending-draft-edit case.
  Future<HomePlanModel> updateApprovedPlan(
    String draftId,
    Map<String, dynamic> plan,
  ) async {
    try {
      // Same request shape as `updateDraft` above — `UpdateHomePlanDraftSchema`
      // (backend) validates the plan's fields directly at the top level of
      // the request body, not wrapped in a `structured_content` envelope.
      final res = await _api.patch('/home-plans/drafts/$draftId', data: plan);

      return HomePlanModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  /// The newest un-approved AI draft for this child, if any — lets a
  /// generated-but-never-approved plan survive navigating away or
  /// restarting the app, instead of only ever being reachable within the
  /// same in-memory session that generated it.
  Future<AiDraftModel?> getPendingDraft(String childId) async {
    try {
      final res = await _api.get(
        '/home-plans/pending',
        params: {'childId': childId},
      );

      return AiDraftModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      final ex = ErrorHandlerService.handle(e);

      if (ex.code == 'NOT_FOUND') {
        return null;
      }

      throw ex;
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
}
