import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/features/parent/providers/parent_provider.dart';
import 'package:naivisense/shared/widgets/app_toast.dart';


class TaskCard extends ConsumerWidget {
  final HomePlanTask task;
  final String planId;
  final bool logged;
  final VoidCallback onLogged;
  final VoidCallback onUnlogged;

  const TaskCard({
    super.key,
    required this.task,
    required this.planId,
    required this.logged,
    required this.onLogged,
    required this.onUnlogged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);
    final state = ref.watch(taskLogProvider);

    // A BoxDecoration only allows a borderRadius when its Border has a
    // uniform color on every side — the mint left-edge accent for a
    // completed task is a different color/width than the other three
    // sides, so it can no longer live on the outer Border (that combo
    // throws "A borderRadius can only be given on borders with uniform
    // colors."). Instead the outer border stays uniform, and the accent
    // is painted as a separate, rounded-left strip layered on top.
    final cardRadius = r.borderRadius(12);

    return Padding(
      padding: EdgeInsets.only(bottom: r.h(10)),
      child: Stack(
        children: [
          Container(
            padding: r.allPadding(14),
            decoration: BoxDecoration(
              color: logged
                  ? AppColors.mintGreen.withValues(alpha: 0.06)
                  : AppColors.surface,
              borderRadius: cardRadius,
              border: Border.all(
                color: logged
                    ? AppColors.mintGreen.withValues(alpha: 0.30)
                    : AppColors.divider,
              ),
            ),
            child: Row(
              children: [
                Text(
                  task.icon,
                  style: TextStyle(
                    fontSize: r.icon(24, tablet: 26, desktop: 28),
                  ),
                ),

                r.gapW(14),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        style: TextStyle(
                          fontWeight: logged
                              ? FontWeight.w500
                              : FontWeight.w600,
                          color: logged
                              ? AppColors.textSecondary
                              : AppColors.textPrimary,
                          decoration: logged
                              ? TextDecoration.lineThrough
                              : null,
                          fontSize: r.sp(15, tablet: 16, desktop: 17),
                        ),
                      ),

                      // Description is never truncated — it wraps over as
                      // many lines as it needs and the card grows with it.
                      if (task.description.isNotEmpty)
                        Text(
                          task.description,
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: r.sp(12, tablet: 13, desktop: 14),
                          ),
                        ),

                      r.gapH(2),

                      Text(
                        '${task.durationMin} min  •  ${task.frequency}',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: r.sp(11, tablet: 12, desktop: 13),
                        ),
                      ),
                    ],
                  ),
                ),

                r.gapW(10),

                logged
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.check_circle,
                            color: AppColors.mintGreen,
                            size: r.icon(20, tablet: 22, desktop: 24),
                          ),
                          r.gapW(8),
                          InkWell(
                            borderRadius: r.borderRadius(8),
                            onTap: state.loading
                                ? null
                                : () async {
                                    final ok = await ref
                                        .read(taskLogProvider.notifier)
                                        .unlogTask(
                                          planId: planId,
                                          taskId: task.taskId,
                                        );

                                    if (ok) {
                                      onUnlogged();
                                    } else if (context.mounted) {
                                      AppToast.showError(
                                        context,
                                        'Failed to undo. Please try again.',
                                      );
                                    }
                                  },
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: r.w(12),
                                vertical: r.h(7),
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: r.borderRadius(8),
                                border: Border.all(color: AppColors.divider),
                              ),
                              child: Text(
                                'Undo',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: r.sp(12, tablet: 13, desktop: 14),
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    : InkWell(
                        borderRadius: r.borderRadius(8),
                        onTap: state.loading
                            ? null
                            : () async {
                                final ok = await ref
                                    .read(taskLogProvider.notifier)
                                    .logTask(
                                      planId: planId,
                                      taskId: task.taskId,
                                    );

                                if (ok) {
                                  onLogged();
                                }
                              },
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: r.w(14),
                            vertical: r.h(8),
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.mintGreen.withValues(
                              alpha: 0.10,
                            ),
                            borderRadius: r.borderRadius(8),
                            border: Border.all(
                              color: AppColors.mintGreen.withValues(
                                alpha: 0.40,
                              ),
                            ),
                          ),
                          child: Text(
                            'Done',
                            style: TextStyle(
                              color: AppColors.mintGreen,
                              fontWeight: FontWeight.w600,
                              fontSize: r.sp(12, tablet: 13, desktop: 14),
                            ),
                          ),
                        ),
                      ),
              ],
            ),
          ),

          if (logged)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: ClipRRect(
                borderRadius: BorderRadius.only(
                  topLeft: cardRadius.topLeft,
                  bottomLeft: cardRadius.bottomLeft,
                ),
                child: Container(width: 4, color: AppColors.mintGreen),
              ),
            ),
        ],
      ),
    );
  }
}
