import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/features/parent/providers/parent_provider.dart';
import 'package:naivisense/features/parent/widget/active_badge.dart';
import 'package:naivisense/features/parent/widget/bullet_item.dart';
import 'package:naivisense/features/parent/widget/simple_section.dart';
import 'package:naivisense/features/parent/widget/task_card.dart';
import '../../../data/models/home_plan.dart';
import '../../../data/repositories/home_plans_repository.dart';
import '../../../shared/widgets/state_widgets.dart' as sw;

class HomePlanSection extends ConsumerWidget {
  const HomePlanSection({super.key, required this.plan});

  final AsyncValue<HomePlanModel?> plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);

    return plan.when(
      skipLoadingOnReload: true,
      loading: () => const sw.ClinicalSectionSkeleton(
        title: 'Home Care Plan',
        icon: Icons.home_outlined,
      ),

      error: (error, stack) =>
          sw.AppErrorState.fromException(error),

      data: (homePlan) {
        if (homePlan == null) {
          return sw.AppEmptyState.noPlans(compact: true);
        }

        return _buildPlan(context, ref, r, homePlan);
      },
    );
  }

  Widget _buildPlan(
    BuildContext context,
    WidgetRef ref,
    Responsive r,
    HomePlanModel plan,
  ) {
    ref.watch(parentTodayClockProvider);
    final logs =
        ref.watch(parentTaskLogsProvider(plan.childId)).valueOrNull ?? const [];
    final tasks = tasksForToday(plan, logs);
    return Container(
      width: double.infinity,
      padding: r.allPadding(16, tablet: 18, desktop: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: r.borderRadius(14, tablet: 16, desktop: 18),
        border: Border.all(
          color: AppColors.primaryBlue.withValues(alpha: 0.12),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: r.allPadding(10),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withValues(alpha: 0.08),
                  borderRadius: r.borderRadius(10),
                ),
                child: Icon(
                  Icons.home_work_outlined,
                  color: AppColors.primaryBlue,
                  size: r.icon(22),
                ),
              ),

              r.gapW(10),

              Expanded(
                child: Text(
                  plan.title,
                  style: TextStyle(
                    fontSize: r.sp(16, tablet: 18, desktop: 19),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),

              ActiveBadge(r: r),
            ],
          ),

          if ((plan.description).trim().isNotEmpty) ...[
            r.gapH(12),

            Text(
              plan.description,
              style: TextStyle(
                fontSize: r.sp(13),
                color: AppColors.textSecondary,
                height: 1.45,
              ),
            ),
          ],

          if (plan.tasks.isNotEmpty) ...[
            r.gapH(18),

            Text(
              "Today's activities",
              style: TextStyle(
                fontSize: r.sp(14, tablet: 15, desktop: 16),
                fontWeight: FontWeight.w700,
              ),
            ),

            r.gapH(10),

            if (tasks.isEmpty) const Text('No tasks scheduled for today'),
            for (final entry in tasks)
              TaskCard(
                task: entry.task,
                planId: plan.id,
                logged: entry.logged,
                onLogged: () =>
                    ref.invalidate(parentTaskLogsProvider(plan.childId)),
                onUnlogged: () =>
                    ref.invalidate(parentTaskLogsProvider(plan.childId)),
              ),
          ],

          if (plan.generalGuidelines.isNotEmpty) ...[
            r.gapH(18),

            SimpleSection(
              title: 'General Guidelines',
              icon: Icons.lightbulb_outline,
              children: plan.generalGuidelines
                  .map((item) => BulletItem(text: item.description))
                  .toList(),
            ),
          ],

          if (plan.dos.isNotEmpty) ...[
            r.gapH(18),

            SimpleSection(
              title: "Do's",
              icon: Icons.check_circle_outline,
              children: plan.dos.map((item) => BulletItem(text: item)).toList(),
            ),
          ],

          if (plan.donts.isNotEmpty) ...[
            r.gapH(18),

            SimpleSection(
              title: "Don'ts",
              icon: Icons.cancel_outlined,
              children: plan.donts
                  .map((item) => BulletItem(text: item))
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMessage(Responsive r, IconData icon, String text) {
    return Container(
      width: double.infinity,
      padding: r.allPadding(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: r.borderRadius(14),
      ),
      child: Column(
        children: [
          Icon(icon, size: r.icon(30), color: AppColors.textSecondary),

          r.gapH(8),

          Text(
            text,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: r.sp(13),
            ),
          ),
        ],
      ),
    );
  }
}
