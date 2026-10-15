import 'package:flutter_riverpod/flutter_riverpod.dart';

/// In-memory feedback for successful task toggles in the plan overview.
/// The Today checklist reads persisted task logs through parentTaskLogsProvider.
class TaskLogSessionNotifier extends Notifier<Map<String, Set<String>>> {
  @override
  Map<String, Set<String>> build() => const {};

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
}

final taskLogSessionProvider =
    NotifierProvider<TaskLogSessionNotifier, Map<String, Set<String>>>(
      TaskLogSessionNotifier.new,
    );
