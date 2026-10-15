import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Record of which home-plan tasks a parent has marked "Done", keyed by
/// plan id.
///
/// State is in-memory only (Riverpod), but it is now hydrated from the
/// backend's persisted `HomeTaskLog` records via [hydrate] — see
/// `parentTaskLogsProvider` and its call site in `ChildDetailTodayTab` —
/// so "Done" state survives a screen reopen / app restart even though
/// this provider itself doesn't do any I/O. [markLogged] still applies
/// the tap immediately for optimistic UI, independent of hydration.
class TaskLogSessionNotifier extends Notifier<Map<String, Set<String>>> {
  /// Plan ids already merged in via [hydrate], so a repeated hydration
  /// call (e.g. on rebuild) is a no-op instead of re-merging or
  /// clobbering taps made after the fetch resolved.
  final Set<String> _hydratedPlanIds = {};

  @override
  Map<String, Set<String>> build() => const {};

  bool isLogged(String planId, String taskId) =>
      state[planId]?.contains(taskId) ?? false;

  void markLogged(String planId, String taskId) {
    final updated = {...?state[planId], taskId};
    state = {...state, planId: updated};
  }

  /// Inverse of [markLogged] — call only after the backend undo call has
  /// actually succeeded (mirrors [markLogged] itself, which the caller
  /// only invokes after a successful `logTask`), so a failed request never
  /// makes the UI show a task as incomplete when it's still persisted as
  /// done.
  void unmarkLogged(String planId, String taskId) {
    final current = state[planId];
    if (current == null || !current.contains(taskId)) return;

    final updated = {...current}..remove(taskId);
    state = {...state, planId: updated};
  }

  /// Merges previously-logged task ids for [planId] in from the backend.
  /// Safe to call multiple times — only the first call per plan has any
  /// effect, and it only adds to (never removes from) already-logged
  /// tasks, so it can't undo an optimistic [markLogged] tap.
  void hydrate(String planId, Iterable<String> taskIds) {
    if (!_hydratedPlanIds.add(planId)) return;
    if (taskIds.isEmpty) return;

    final updated = {...?state[planId], ...taskIds};
    state = {...state, planId: updated};
  }
}

final taskLogSessionProvider =
    NotifierProvider<TaskLogSessionNotifier, Map<String, Set<String>>>(
      TaskLogSessionNotifier.new,
    );
