import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/child.dart';
import '../../../shared/widgets/child_care_workspace.dart';
import '../providers/parent_provider.dart';
import '../widget/child_detail_today_tab.dart';
import '../widget/child_detail_progress_tab.dart';
import '../widget/child_detail_plan_tab.dart';
import '../widget/child_detail_history_tab.dart';
import 'chatbot_screen.dart';

class ChildDetailScreen extends ConsumerWidget {
  final ChildModel child;
  final int initialTab;
  const ChildDetailScreen({
    super.key,
    required this.child,
    this.initialTab = 0,
  });
  @override
  Widget build(BuildContext context, WidgetRef ref) => ChildCareWorkspace(
    key: ValueKey(child.id),
    child: child,
    initialTab: initialTab,
    gradient: AppColors.parentGradient,
    onAi: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatbotScreen(initialChild: child),
      ),
    ),
    onAlert: () =>
        context.push('/parent/child/${child.id}/alert', extra: child),
    onRefresh: (tab) async {
      ref.invalidate(parentSessionsProvider(child.id));
      ref.invalidate(parentPendingAttendanceProvider(child.id));
      ref.invalidate(parentUpcomingSessionsProvider(child.id));
      ref.invalidate(parentScheduledSessionProvider(child.id));
      ref.invalidate(parentActivePlanProvider(child.id));
      ref.invalidate(parentTaskLogsProvider(child.id));
      ref.invalidate(parentDietPlanProvider(child.id));
      ref.invalidate(parentAlertsProvider(child.id));
      ref.invalidate(parentGoalsProvider(child.id));
      ref.invalidate(parentReviewsProvider(child.id));
      ref.invalidate(parentVideosProvider(child.id));
      ref.invalidate(parentAssessmentProvider(child.id));
      final reads = switch (tab) {
        0 => <Future<Object?>>[
          ref.read(parentPendingAttendanceProvider(child.id).future),
          ref.read(parentUpcomingSessionsProvider(child.id).future),
          ref.read(parentAlertsProvider(child.id).future),
          ref.read(parentActivePlanProvider(child.id).future),
          ref.read(parentTaskLogsProvider(child.id).future),
        ],
        1 => <Future<Object?>>[
          ref.read(parentSessionsProvider(child.id).future),
          ref.read(parentAssessmentProvider(child.id).future),
        ],
        2 => <Future<Object?>>[
          ref.read(parentActivePlanProvider(child.id).future),
          ref.read(parentDietPlanProvider(child.id).future),
          ref.read(parentGoalsProvider(child.id).future),
          ref.read(parentScheduledSessionProvider(child.id).future),
        ],
        _ => <Future<Object?>>[
          ref.read(parentSessionsProvider(child.id).future),
          ref.read(parentAlertsProvider(child.id).future),
          ref.read(parentVideosProvider(child.id).future),
          ref.read(parentReviewsProvider(child.id).future),
        ],
      };
      // Each provider exposes its own typed error/retry state to its section.
      await Future.wait(
        reads.map(
          (read) =>
              read.then<void>((_) {}, onError: (Object _, StackTrace __) {}),
        ),
      );
    },
    tabBuilder: (context, tab) => Consumer(
      builder: (context, ref, _) => switch (tab) {
        0 => ChildDetailTodayTab(
          child: child,
          pendingAttendance: ref.watch(
            parentPendingAttendanceProvider(child.id),
          ),
          upcomingSessions: ref.watch(parentUpcomingSessionsProvider(child.id)),
          alerts: ref.watch(parentAlertsProvider(child.id)),
          plan: ref.watch(parentActivePlanProvider(child.id)),
        ),
        1 => ChildDetailProgressTab(
          childId: child.id,
          childName: child.name,
          sessions: ref.watch(parentSessionsProvider(child.id)),
          assessment: ref.watch(parentAssessmentProvider(child.id)),
        ),
        2 => ChildDetailPlanTab(
          plan: ref.watch(parentActivePlanProvider(child.id)),
          dietPlan: ref.watch(parentDietPlanProvider(child.id)),
          goals: ref.watch(parentGoalsProvider(child.id)),
          scheduledSession: ref.watch(parentScheduledSessionProvider(child.id)),
        ),
        _ => ChildDetailHistoryTab(
          child: child,
          sessions: ref.watch(parentSessionsProvider(child.id)),
          alerts: ref.watch(parentAlertsProvider(child.id)),
          videos: ref.watch(parentVideosProvider(child.id)),
          reviews: ref.watch(parentReviewsProvider(child.id)),
        ),
      },
    ),
  );
}
