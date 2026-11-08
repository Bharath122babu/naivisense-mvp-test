import '../../../core/utils/plan_schedule.dart';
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
import '../../../data/services/error_handler_service.dart';
import '../../../shared/widgets/state_widgets.dart' as sw;

class HomePlanSection extends ConsumerWidget {
  const HomePlanSection({super.key, required this.plan});

  final AsyncValue<HomePlanModel?> plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);

    return plan.when(
      loading: () => const Center(child: CircularProgressIndicator()),

      error: (error, stack) =>
          _buildMessage(r, Icons.error_outline, 'Unable to load home plan'),

      data: (homePlan) {
        if (homePlan == null) {
          return _buildMessage(r, Icons.home_outlined, 'No active home plan');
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
    final taskLogs = ref.watch(parentTaskLogsProvider(plan.childId));
    final completionKnown = !taskLogs.isLoading && !taskLogs.hasError;
    final logs = completionKnown
        ? (taskLogs.valueOrNull ?? const <HomeTaskLogEntry>[])
        : const <HomeTaskLogEntry>[];
    final planLogs = logs.where((log) => log.planId == plan.id).toList();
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

              if (plan.isCurrent)
                ActiveBadge(r: r)
              else
                const Text('Outside plan dates'),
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
              'Plan activities',
              style: TextStyle(
                fontSize: r.sp(14, tablet: 15, desktop: 16),
                fontWeight: FontWeight.w700,
              ),
            ),

            r.gapH(10),

            if (taskLogs.isLoading)
              const LinearProgressIndicator(
                semanticsLabel: 'Loading task completion',
              ),
            if (taskLogs.hasError)
              sw.ErrorWidget(
                message:
                    'Completion unavailable. Instructions remain available. ${ErrorHandlerService.handle(taskLogs.error!).message}',
                onRetry: () =>
                    ref.invalidate(parentTaskLogsProvider(plan.childId)),
              ),
            for (final task in plan.tasks)
              TaskCard(
                task: task,
                planId: plan.id,
                logged:
                    completionKnown &&
                    taskLoggedForPeriod(task, planLogs, plan.centerNow),
                completionKnown: completionKnown,
                reviewStatus: completionKnown
                    ? taskReviewForPeriod(task, planLogs, plan.centerNow)
                    : null,
                enabled:
                    plan.isCurrent &&
                    isPlanItemScheduled(
                      task.frequency,
                      task.daysOfWeek,
                      plan.centerNow,
                    ),
                onLogged: () =>
                    ref.invalidate(parentTaskLogsProvider(plan.childId)),
                onUnlogged: () =>
                    ref.invalidate(parentTaskLogsProvider(plan.childId)),
              ),
          ],

          if (!plan.isCurrent)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'This plan is outside its active dates. Contact your care team for the current plan.',
              ),
            ),
          if (plan.safety.isNotEmpty) ...[
            r.gapH(18),
            SimpleSection(
              title: 'Safety',
              icon: Icons.health_and_safety_outlined,
              children: plan.safety
                  .map((text) => BulletItem(text: text))
                  .toList(),
            ),
          ],
          if (plan.caregiverInstructions != null) ...[
            for (final entry in <String, List<String>>{
              'Communication': plan.caregiverInstructions!.communication,
              'Reward system': plan.caregiverInstructions!.rewardSystem,
              'Routine support': plan.caregiverInstructions!.routineSupport,
              'What to watch for':
                  plan.caregiverInstructions!.observationPoints,
            }.entries)
              if (entry.value.isNotEmpty) ...[
                r.gapH(18),
                SimpleSection(
                  title: entry.key,
                  icon: Icons.family_restroom,
                  children: entry.value
                      .map((text) => BulletItem(text: text))
                      .toList(),
                ),
              ],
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
