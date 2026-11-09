import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/home_plan.dart';
import '../../../data/services/error_handler_service.dart';
import '../../../shared/widgets/app_toast.dart';
import '../providers/parent_provider.dart';

class TaskCard extends ConsumerWidget {
  final HomePlanTask task;
  final String planId;
  final bool logged;
  final bool enabled;
  final bool completionKnown;
  final String? reviewStatus;
  final VoidCallback onLogged;
  final VoidCallback onUnlogged;
  const TaskCard({
    super.key,
    required this.task,
    required this.planId,
    required this.logged,
    this.enabled = true,
    this.completionKnown = true,
    this.reviewStatus,
    required this.onLogged,
    required this.onUnlogged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);
    final state = ref.watch(taskLogProvider);
    final reviewed = reviewStatus == 'approved' || reviewStatus == 'rejected';
    Future<void> changeCompletion() async {
      try {
        final notifier = ref.read(taskLogProvider.notifier);
        final ok = logged
            ? await notifier.unlogTask(planId: planId, taskId: task.taskId)
            : await notifier.logTask(planId: planId, taskId: task.taskId);
        if (!context.mounted) return;
        if (ok) {
          if (logged) {
            onUnlogged();
          } else {
            onLogged();
          }
        } else {
          AppToast.showError(
            context,
            ref.read(taskLogProvider).error ??
                'Could not save this change. Refresh completion before trying again.',
          );
        }
      } catch (error) {
        if (context.mounted)
          AppToast.showError(
            context,
            ErrorHandlerService.handle(error).message,
          );
      }
    }

    return Padding(
      padding: EdgeInsets.only(bottom: r.h(10)),
      child: Container(
        padding: r.allPadding(14),
        decoration: BoxDecoration(
          color: logged
              ? AppColors.mintGreen.withValues(alpha: .06)
              : AppColors.surface,
          borderRadius: r.borderRadius(12),
          border: Border.all(
            color: logged
                ? AppColors.mintGreen.withValues(alpha: .30)
                : AppColors.divider,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.icon,
                  style: TextStyle(
                    fontSize: r.icon(24, tablet: 26, desktop: 28),
                  ),
                ),
                r.gapW(12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          decoration: logged
                              ? TextDecoration.lineThrough
                              : null,
                          fontSize: r.sp(15, tablet: 16, desktop: 17),
                        ),
                      ),
                      if (task.description.isNotEmpty)
                        Text(
                          task.description,
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: r.sp(12, tablet: 13, desktop: 14),
                          ),
                        ),
                      const SizedBox(height: 4),
                      Text(
                        '${task.durationMin} min • ${task.frequency}',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: r.sp(11, tablet: 12, desktop: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (task.instructions.isNotEmpty ||
                task.materials.isNotEmpty ||
                task.targetCount > 0)
              Material(
                color: Colors.transparent,
                child: ExpansionTile(
                  key: PageStorageKey(
                    'task-instructions/$planId/${task.taskId}',
                  ),
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Activity instructions'),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (task.targetCount > 0)
                      Text('Target: ${task.targetCount}'),
                    if (task.materials.isNotEmpty)
                      Text('Materials: ${task.materials.join(', ')}'),
                    for (var i = 0; i < task.instructions.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text('${i + 1}. ${task.instructions[i]}'),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                if (logged)
                  Text(
                    reviewStatus == 'approved'
                        ? 'Verified by care team'
                        : 'Reported complete',
                    style: TextStyle(color: AppColors.mintGreen),
                  ),
                if (state.loading)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: logged
                        ? AppColors.textSecondary
                        : AppColors.mintGreen,
                  ),
                  onPressed:
                      !enabled || !completionKnown || reviewed || state.loading
                      ? null
                      : changeCompletion,
                  icon: Icon(logged ? Icons.undo : Icons.check, size: 18),
                  label: Text(
                    !completionKnown
                        ? 'Completion unavailable'
                        : reviewStatus == 'approved'
                        ? 'Verified'
                        : reviewStatus == 'rejected'
                        ? 'Reviewed - contact care team'
                        : !enabled
                        ? 'Not scheduled today'
                        : logged
                        ? 'Undo'
                        : 'Mark done',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
