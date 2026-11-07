import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/data/repositories/home_plans_repository.dart';
import 'package:naivisense/features/center_head/providers/center_head_provider.dart';
import '../empty_card.dart';
import '../loading_card.dart';
import '../plan_bullet_section.dart';
import '../section_header.dart';
import '../task_progress.dart';

class TaskCard extends StatefulWidget {
  final Responsive r;
  final HomePlanTask task;
  final TaskProgress progress;

  const _TaskCard({
    required this.r,
    required this.task,
    required this.progress,
  });

  @override
  State<TaskCard> createState() => TaskCardState();
}

class TaskCardState extends State<TaskCard> {
  bool _open = false;

  (String, Color) get _todayTag => switch (widget.progress.today) {
    TodayStatus.done => ('Done today', AppColors.mintGreen),
    TodayStatus.awaitingReview => ('Awaiting review', AppColors.primaryBlue),
    TodayStatus.rejected => ('Rejected — redo', AppColors.softCoral),
    TodayStatus.notDone => ('Not done yet', AppColors.warmYellow),
  };

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final task = widget.task;
    final progress = widget.progress;
    final (tagLabel, tagColor) = _todayTag;
    final isDue = progress.today == TodayStatus.notDone;
    final expectedThisWeek = progress.last7Days.where((d) => d.expected).length;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(12),
        border: Border.all(
          color: isDue
              ? AppColors.warmYellow.withValues(alpha: .5)
              : AppColors.divider,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            borderRadius: r.borderRadius(12),
            child: Padding(
              padding: r.allPadding(11, tablet: 12, desktop: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      task.icon,
                      style: TextStyle(
                        fontSize: r.sp(17, tablet: 18, desktop: 18),
                      ),
                    ),
                  ),
                  r.gapW(9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                task.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: r.sp(12.5, tablet: 13, desktop: 13),
                                ),
                              ),
                            ),
                            r.gapW(6),
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: r.w(6),
                                vertical: r.h(2.5),
                              ),
                              decoration: BoxDecoration(
                                color: tagColor.withValues(alpha: .14),
                                borderRadius: r.borderRadius(6),
                              ),
                              child: Text(
                                tagLabel,
                                style: TextStyle(
                                  fontSize: r.sp(8.5),
                                  fontWeight: FontWeight.w700,
                                  color: tagColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        r.gapH(4),
                        Row(
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (final day in progress.last7Days) ...[
                                  StreakDot(day: day),
                                  const SizedBox(width: 3),
                                ],
                              ],
                            ),
                            r.gapW(6),
                            Flexible(
                              child: Text(
                                '${progress.approvedThisWeek}/$expectedThisWeek this week',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: r.sp(9.5),
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? .5 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: Icon(
                      Icons.keyboard_arrow_down,
                      size: r.icon(18),
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          ClipRect(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _open
                  ? TaskDetail(r: r, task: task, progress: progress)
                  : const SizedBox(width: double.infinity),
            ),
          ),
        ],
      ),
    );
  }
}

class StreakDot extends StatelessWidget {
  final DayProgress day;

  const StreakDot({required this.day});

  @override
  Widget build(BuildContext context) {
    Color color;
    BoxBorder? border;

    if (day.status == 'approved') {
      color = AppColors.mintGreen;
    } else if (day.status == 'pending') {
      color = AppColors.primaryBlue;
    } else if (day.status == 'rejected') {
      color = AppColors.softCoral;
    } else if (day.missed) {
      color = AppColors.softCoral.withValues(alpha: .12);
      border = Border.all(color: AppColors.softCoral, width: 1);
    } else {
      color = AppColors.divider;
    }

    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: color,
        border: border,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

/// Full field set for one task, revealed on expand. Every block is
/// conditional on the field actually having content — nothing here
/// invents a value the plan doesn't have.
class TaskDetail extends StatelessWidget {
  final Responsive r;
  final HomePlanTask task;
  final TaskProgress progress;

  const TaskDetail({
    required this.r,
    required this.task,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final modeParts = <String>[
      '${task.durationMin} min',
      task.frequency == 'weekly' && task.daysOfWeek.isNotEmpty
          ? task.daysOfWeek
                .map((d) => d[0].toUpperCase() + d.substring(1, 3))
                .join(', ')
          : 'daily',
      if (task.targetCount > 1) '×${task.targetCount}',
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(
        r.w(38, tablet: 40, desktop: 40),
        0,
        r.w(11, tablet: 12, desktop: 12),
        r.h(11, tablet: 12, desktop: 12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            padding: r.allPadding(9, tablet: 10, desktop: 10),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: r.borderRadius(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (progress.lastLoggedAt != null)
                  ProgressLine(
                    r: r,
                    label: 'Last done',
                    value: AppDateUtils.timeAgo(progress.lastLoggedAt!),
                  ),
                ProgressLine(
                  r: r,
                  label: 'Today',
                  value: switch (progress.today) {
                    TodayStatus.done => 'Approved',
                    TodayStatus.awaitingReview => 'Submitted, awaiting review',
                    TodayStatus.rejected => 'Rejected',
                    TodayStatus.notDone => 'Not logged yet',
                  },
                  valueColor: switch (progress.today) {
                    TodayStatus.done => AppColors.mintGreen,
                    TodayStatus.awaitingReview => AppColors.primaryBlue,
                    TodayStatus.rejected => AppColors.softCoral,
                    TodayStatus.notDone => AppColors.warmYellow,
                  },
                ),
              ],
            ),
          ),

          if (task.description.trim().isNotEmpty)
            ..._block(
              r,
              'Description',
              Text(task.description, style: _bodyStyle(r)),
            ),

          if (task.goals.isNotEmpty)
            ..._block(r, 'Goals', _bulletList(r, task.goals)),

          if (task.benefits.isNotEmpty)
            ..._block(r, 'Benefits', _bulletList(r, task.benefits)),

          if (task.materials.isNotEmpty)
            ..._block(
              r,
              'Materials',
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: task.materials
                    .map((m) => MiniChip(r: r, text: m))
                    .toList(),
              ),
            ),

          if (task.instructions.isNotEmpty)
            ..._block(r, 'Steps', _bulletList(r, task.instructions)),

          if (task.notes.trim().isNotEmpty)
            ..._block(r, 'Notes', Text(task.notes, style: _bodyStyle(r))),

          ..._block(
            r,
            'Schedule',
            Text(modeParts.join(' · '), style: _bodyStyle(r)),
          ),
        ],
      ),
    );
  }

  TextStyle _bodyStyle(Responsive r) => TextStyle(
    fontSize: r.sp(11.5),
    color: AppColors.textPrimary,
    height: 1.45,
  );

  Widget _bulletList(Responsive r, List<String> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in items)
          Padding(
            padding: EdgeInsets.only(bottom: r.h(3)),
            child: Text('•  $item', style: _bodyStyle(r)),
          ),
      ],
    );
  }

  // Each field (Description, Goals, Benefits, ...) now gets its own boxed
  // container — previously just a label + bare content, all fields ran
  // together with nothing to tell them apart at a glance.
  List<Widget> _block(Responsive r, String label, Widget content) {
    return [
      r.gapH(9),
      Container(
        width: double.infinity,
        padding: r.allPadding(9, tablet: 10, desktop: 10),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: r.borderRadius(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label.toUpperCase(),
              style: TextStyle(
                fontSize: r.sp(8.5),
                fontWeight: FontWeight.w700,
                letterSpacing: .3,
                color: AppColors.textSecondary,
              ),
            ),
            r.gapH(4),
            content,
          ],
        ),
      ),
    ];
  }
}

class ProgressLine extends StatelessWidget {
  final Responsive r;
  final String label;
  final String value;
  final Color? valueColor;

  const ProgressLine({
    required this.r,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: r.h(4)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: r.sp(10.5),
              color: AppColors.textSecondary,
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: r.sp(10.5),
                fontWeight: FontWeight.w700,
                color: valueColor ?? AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class MiniChip extends StatelessWidget {
  final Responsive r;
  final String text;

  const MiniChip({required this.r, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: r.w(8), vertical: r.h(3)),
      decoration: BoxDecoration(
        color: AppColors.background,
        border: Border.all(color: AppColors.divider),
        borderRadius: r.borderRadius(20),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: r.sp(10.5), color: AppColors.textSecondary),
      ),
    );
  }
}

/// Mobile only — the guidance content collapsed behind one toggle, same
/// `AnimatedSize` accordion pattern as everything else on this screen.
