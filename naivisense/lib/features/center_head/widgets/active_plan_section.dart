import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/data/repositories/home_plans_repository.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../providers/center_head_provider.dart';
import 'empty_card.dart';
import 'loading_card.dart';
import 'plan_bullet_section.dart';
import 'section_header.dart';
import 'task_progress.dart';

/// Approved "Home Plan Timeline" redesign (Direction B, Day Timeline,
/// refined with per-task progress). Replaces the previous single long
/// card with: a header (title/status/dates/therapist/description/weekly
/// progress ring), a Morning/Afternoon/Evening timeline of expandable
/// task cards — each showing every field the backend already had but
/// this report never rendered (description, goals, benefits, materials,
/// instructions, per-task notes, schedule) plus a real per-task 7-day
/// streak + today status from [adminChildTaskLogsProvider] — and a
/// "Program Guidance" section (guidelines with their real category+
/// title, do's/don'ts, safety, all 4 caregiver-instruction groups,
/// notes) that's collapsed by default on mobile and always open beside
/// the timeline on tablet/desktop (the same left/right split
/// `ChildDetailPlanTab` already uses for Parent at these widths).
///
/// `child` is now required (previously only `plan` was) — resolving the
/// owning therapist's name uses the same `child.therapists` lookup
/// `NextSessionCard`/`SessionHistorySection`/`ScheduledSessionsSection`
/// already do.
import 'active_plan/active_plan_timeline.dart';
import 'active_plan/active_plan_task_card.dart';
import 'active_plan/active_plan_guidelines.dart';

class ActivePlanSection extends ConsumerWidget {
  final AsyncValue<HomePlanModel?> plan;
  final ChildModel child;

  const ActivePlanSection({super.key, required this.plan, required this.child});

  String _therapistName(String therapistId) {
    if (therapistId.isEmpty) return 'Not assigned';
    for (final t in child.therapists) {
      if (t.therapistId == therapistId) {
        if (t.therapistName != null && t.therapistName!.isNotEmpty)
          return t.therapistName!;
        break;
      }
    }
    return therapistId.length <= 8 ? therapistId : therapistId.substring(0, 8);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Home Plan',
          icon: Icons.assignment_outlined,
        ),

        r.gapH(12, tablet: 14, desktop: 16),

        plan.when(
          loading: () => const LoadingCard(),

          error: (e, _) => const EmptyCard(message: 'Could not load plan'),

          data: (p) {
            if (p == null) {
              return const EmptyCard(message: 'No active home plan');
            }

            // Only fetched once the plan (and so its id) is known — not
            // eagerly, and not a second child-level fetch.
            final taskLogs = ref.watch(adminChildTaskLogsProvider(p.id));

            return HomePlanTimeline(
              r: r,
              plan: p,
              therapistName: _therapistName(p.therapistId),
              taskLogs: taskLogs.valueOrNull ?? const [],
            );
          },
        ),
      ],
    );
  }
}

bool _hasGuidance(HomePlanModel plan) {
  return plan.generalGuidelines.isNotEmpty ||
      plan.dos.isNotEmpty ||
      plan.donts.isNotEmpty ||
      plan.safety.isNotEmpty ||
      plan.caregiverInstructions != null ||
      plan.notes.trim().isNotEmpty;
}

/// The whole redesigned body: header, timeline, guidance — arranged
/// stacked on mobile, or header-then-two-columns on tablet/desktop.
