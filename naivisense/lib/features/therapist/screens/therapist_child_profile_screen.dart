import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/child.dart';
import '../../../shared/widgets/child_care_workspace.dart';
import '../../assessments/providers/assessment_provider.dart';
import '../../parent/screens/chatbot_screen.dart';
import '../providers/therapist_provider.dart';
import '../widgets/child/tabs/therapist_today_tab.dart';
import '../widgets/child/tabs/therapist_progress_tab.dart';
import '../widgets/child/tabs/therapist_plan_tab.dart';
import '../widgets/child/tabs/therapist_history_tab.dart';

class TherapistChildProfileScreen extends ConsumerWidget {
  final ChildModel child;
  const TherapistChildProfileScreen({super.key, required this.child});
  @override
  Widget build(BuildContext context, WidgetRef ref) => ChildCareWorkspace(
    key: ValueKey(child.id),
    child: child,
    gradient: AppColors.therapistGradient,
    onAi: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatbotScreen(initialChild: child, clinical: true),
      ),
    ),
    onRefresh: (tab) async {
      ref.invalidate(therapistChildSessionsProvider(child.id));
      ref.invalidate(therapistChildNextSessionProvider(child.id));
      ref.invalidate(therapistChildPlanProvider(child.id));
      ref.invalidate(therapistChildDietPlanProvider(child.id));
      ref.invalidate(therapistChildPendingHomePlanDraftProvider(child.id));
      ref.invalidate(therapistChildPendingDietPlanDraftProvider(child.id));
      ref.invalidate(childAssessmentsProvider(child.id));
      ref.invalidate(therapistChildGoalsProvider(child.id));
      ref.invalidate(therapistChildReviewsProvider(child.id));
      ref.invalidate(therapistChildVideosProvider(child.id));
      ref.invalidate(therapistAiDraftsProvider(child.id));
      ref.invalidate(therapistSessionNotesProvider);
      final reads = switch (tab) {
        0 => <Future<Object?>>[
          ref.read(therapistChildSessionsProvider(child.id).future),
          ref.read(therapistChildNextSessionProvider(child.id).future),
        ],
        1 => <Future<Object?>>[
          ref.read(therapistChildSessionsProvider(child.id).future),
          ref.read(childAssessmentsProvider(child.id).future),
        ],
        2 => <Future<Object?>>[
          ref.read(therapistChildPlanProvider(child.id).future),
          ref.read(therapistChildDietPlanProvider(child.id).future),
          ref.read(therapistChildGoalsProvider(child.id).future),
          ref.read(therapistAiDraftsProvider(child.id).future),
        ],
        _ => <Future<Object?>>[
          ref.read(therapistChildSessionsProvider(child.id).future),
          ref.read(therapistChildReviewsProvider(child.id).future),
          ref.read(therapistChildVideosProvider(child.id).future),
        ],
      };
      await Future.wait(
        reads.map(
          (read) =>
              read.then<void>((_) {}, onError: (Object _, StackTrace __) {}),
        ),
      );
    },
    tabBuilder: (context, tab) => Consumer(
      builder: (context, ref, _) => switch (tab) {
        0 => TherapistTodayTab(
          child: child,
          sessions: ref.watch(therapistChildSessionsProvider(child.id)),
          nextSession: ref.watch(therapistChildNextSessionProvider(child.id)),
        ),
        1 => TherapistProgressTab(
          child: child,
          sessions: ref.watch(therapistChildSessionsProvider(child.id)),
          assessments: ref.watch(childAssessmentsProvider(child.id)),
        ),
        2 => TherapistPlanTab(
          child: child,
          activeHomePlan: ref.watch(therapistChildPlanProvider(child.id)),
          homePlanDraftState: ref.watch(homePlanProvider(child.id)),
          approvedDietPlan: ref.watch(therapistChildDietPlanProvider(child.id)),
          dietPlanDraftState: ref.watch(dietPlanProvider(child.id)),
          goals: ref.watch(therapistChildGoalsProvider(child.id)),
          aiDrafts: ref.watch(therapistAiDraftsProvider(child.id)),
        ),
        _ => TherapistHistoryTab(
          child: child,
          sessions: ref.watch(therapistChildSessionsProvider(child.id)),
          reviews: ref.watch(therapistChildReviewsProvider(child.id)),
          videos: ref.watch(therapistChildVideosProvider(child.id)),
        ),
      },
    ),
  );
}
