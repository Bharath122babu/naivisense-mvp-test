import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/diet_plan.dart';
import 'package:naivisense/data/repositories/diet_plans_repository.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../providers/center_head_provider.dart';
import 'empty_card.dart';
import 'loading_card.dart';
import 'meal_progress.dart';
import 'section_header.dart';
import 'task_progress.dart' show TodayStatus, DayProgress, PlanWeeklyRollup;

/// Approved "Meal Timeline" redesign (Diet Chart Direction A) — the same
/// Day Timeline treatment `ActivePlanSection` (Home Plan) already got:
/// a header (title/status/dates/therapist/description/weekly progress
/// ring) and a connected vertical timeline of expandable meal cards, each
/// showing every field the backend already had (foods+quantities,
/// instructions, schedule) plus a real per-meal 7-day streak + today
/// status from [adminChildMealLogsProvider].
///
/// Program Guidance is intentionally absent here — checked every diet
/// plan in the database and `general_guidelines`/`dos`/`donts`/`safety`/
/// `caregiver_instructions` are empty on all of them (the AI generator
/// for diet plans has never produced this content, unlike Home Plan's).
/// Building a section that would always render empty isn't worth it; if
/// that generation gap is fixed later, the exact same `PlanBulletSection`
/// component already proven on Home Plan can be reused here.
///
/// `child` is required (previously only `plan` was) — resolving the
/// owning therapist's name uses the same `child.therapists` lookup
/// `ActivePlanSection`/`NextSessionCard`/`SessionHistorySection` already
/// do.
class DietPlanSection extends ConsumerWidget {
  final AsyncValue<DietPlanModel?> plan;
  final ChildModel child;

  const DietPlanSection({super.key, required this.plan, required this.child});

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
          title: 'Diet Chart',
          icon: Icons.restaurant_outlined,
        ),

        r.gapH(12, tablet: 14, desktop: 16),

        plan.when(
          loading: () => const LoadingCard(),

          error: (e, _) => const EmptyCard(message: 'Could not load diet plan'),

          data: (p) {
            if (p == null) {
              return const EmptyCard(message: 'No active diet plan');
            }

            // Only fetched once the plan (and so its id) is known — not
            // eagerly, and not a second child-level fetch.
            final mealLogs = ref.watch(adminChildMealLogsProvider(p.id));

            return _DietPlanTimeline(
              r: r,
              plan: p,
              therapistName: _therapistName(p.therapistId),
              mealLogs: mealLogs.valueOrNull ?? const [],
            );
          },
        ),
      ],
    );
  }
}

/// Meals sorted chronologically by `scheduledTime` — meals with no
/// scheduled time sort last, in their original order (a stable sort, not
/// left to whatever order `List.sort` happens to produce for ties).
List<Meal> _sortedMeals(List<Meal> meals) {
  final indexed = List.generate(meals.length, (i) => (i, meals[i]));
  indexed.sort((a, b) {
    final ta = _minutesOf(a.$2.scheduledTime);
    final tb = _minutesOf(b.$2.scheduledTime);
    if (ta == null && tb == null) return a.$1.compareTo(b.$1);
    if (ta == null) return 1;
    if (tb == null) return -1;
    final cmp = ta.compareTo(tb);
    return cmp != 0 ? cmp : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}

int? _minutesOf(String time) {
  final parts = time.split(':');
  if (parts.length != 2) return null;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null) return null;
  return h * 60 + m;
}

String _mealEmoji(String mealTime) => switch (mealTime) {
  'breakfast' => '🥣',
  'lunch' => '🥪',
  'dinner' => '🍽️',
  'snack' => '🍎',
  _ => '🍽️',
};

/// The whole redesigned body: header + timeline — single column on
/// mobile, two columns on tablet/desktop (no guidance column to fill the
/// other half, unlike Home Plan).
class _DietPlanTimeline extends StatelessWidget {
  final Responsive r;
  final DietPlanModel plan;
  final String therapistName;
  final List<MealLogEntry> mealLogs;

  const _DietPlanTimeline({
    required this.r,
    required this.plan,
    required this.therapistName,
    required this.mealLogs,
  });

  @override
  Widget build(BuildContext context) {
    final rollup = computeMealsWeeklyRollup(
      plan.meals,
      mealLogs,
      now: plan.centerNow,
    );
    final header = _PlanHeader(
      r: r,
      plan: plan,
      therapistName: therapistName,
      rollup: rollup,
    );
    final meals = _sortedMeals(plan.meals);

    if (meals.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          r.gapH(16),
          Text(
            'No meals in this plan yet',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: r.sp(12.5),
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      );
    }

    if (r.isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          r.gapH(16),
          _MealTimelineColumn(
            r: r,
            meals: meals,
            mealLogs: mealLogs,
            now: plan.centerNow,
          ),
        ],
      );
    }

    // Two columns (odd/even meals) instead of Home Plan's timeline +
    // guidance split — there's no guidance column here to fill the other
    // half.
    final left = <Meal>[];
    final right = <Meal>[];
    for (var i = 0; i < meals.length; i++) {
      (i.isEven ? left : right).add(meals[i]);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        r.gapH(20),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _MealTimelineColumn(
                r: r,
                meals: left,
                mealLogs: mealLogs,
                now: plan.centerNow,
              ),
            ),
            r.gapW(24, tablet: 24, desktop: 32),
            Expanded(
              child: _MealTimelineColumn(
                r: r,
                meals: right,
                now: plan.centerNow,
                mealLogs: mealLogs,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Title, Active badge, date range, therapist, description, and the
/// weekly progress ring — same layout `_PlanHeader` already established
/// for Home Plan.
class _PlanHeader extends StatelessWidget {
  final Responsive r;
  final DietPlanModel plan;
  final String therapistName;
  final PlanWeeklyRollup rollup;

  const _PlanHeader({
    required this.r,
    required this.plan,
    required this.therapistName,
    required this.rollup,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: r.allPadding(13, tablet: 16, desktop: 18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(14, tablet: 16, desktop: 16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (plan.title.isNotEmpty)
                Expanded(
                  child: Text(
                    plan.title,
                    style: TextStyle(
                      fontSize: r.sp(14.5, tablet: 16, desktop: 17),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              if (plan.isActive) ...[
                r.gapW(8),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: r.w(8),
                    vertical: r.h(3),
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.mintGreen.withValues(alpha: .14),
                    borderRadius: r.borderRadius(8),
                  ),
                  child: Text(
                    'Active',
                    style: TextStyle(
                      color: AppColors.mintGreen,
                      fontWeight: FontWeight.w600,
                      fontSize: r.sp(10.5),
                    ),
                  ),
                ),
              ],
            ],
          ),

          r.gapH(7, tablet: 8, desktop: 8),

          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              _MetaRow(
                icon: Icons.date_range_outlined,
                text:
                    '${AppDateUtils.formatDate(plan.startDate)} – ${AppDateUtils.formatDate(plan.endDate)}',
                r: r,
              ),
              _MetaRow(icon: Icons.person_outline, text: therapistName, r: r),
            ],
          ),

          if ((plan.description ?? '').trim().isNotEmpty) ...[
            r.gapH(9, tablet: 10, desktop: 11),
            Text(
              plan.description!,
              style: TextStyle(
                fontSize: r.sp(12, tablet: 12.5, desktop: 13),
                color: AppColors.textSecondary,
                height: 1.45,
              ),
            ),
          ],

          if (rollup.expected > 0) ...[
            r.gapH(12, tablet: 13, desktop: 14),
            Container(height: 1, color: AppColors.divider),
            r.gapH(12, tablet: 13, desktop: 14),
            Row(
              children: [
                SizedBox(
                  width: r.w(38),
                  height: r.w(38),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: rollup.fraction.clamp(0, 1),
                        strokeWidth: 4,
                        backgroundColor: AppColors.divider,
                        valueColor: const AlwaysStoppedAnimation(
                          AppColors.mintGreen,
                        ),
                      ),
                      Text(
                        '${(rollup.fraction * 100).round()}%',
                        style: TextStyle(
                          fontSize: r.sp(9),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                r.gapW(10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${rollup.approved} of ${rollup.expected} meals logged this week',
                        style: TextStyle(
                          fontSize: r.sp(12, tablet: 12.5, desktop: 13),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (rollup.pending > 0 || rollup.missed > 0) ...[
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (rollup.pending > 0)
                              '${rollup.pending} awaiting your review',
                            if (rollup.missed > 0) '${rollup.missed} missed',
                          ].join(' · '),
                          style: TextStyle(
                            fontSize: r.sp(11),
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  final IconData icon;
  final String text;
  final Responsive r;

  const _MetaRow({required this.icon, required this.text, required this.r});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: r.icon(13, tablet: 14, desktop: 14),
          color: AppColors.textSecondary,
        ),
        r.gapW(5),
        Text(
          text,
          style: TextStyle(
            fontSize: r.sp(11.5, tablet: 12, desktop: 12.5),
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// One connected vertical timeline of meal cards — used both as the
/// single mobile column and as each half of the tablet/desktop 2-column
/// split.
class _MealTimelineColumn extends StatelessWidget {
  final DateTime now;
  final Responsive r;
  final List<Meal> meals;
  final List<MealLogEntry> mealLogs;

  const _MealTimelineColumn({
    required this.now,
    required this.r,
    required this.meals,
    required this.mealLogs,
  });

  @override
  Widget build(BuildContext context) {
    if (meals.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < meals.length; i++)
          Padding(
            padding: EdgeInsets.only(
              bottom: i == meals.length - 1 ? 0 : r.h(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Fixed-size dot + short connector — same reasoning as
                // Home Plan's timeline: not stretched to the card's full
                // (possibly-expanded) height, so nothing here can
                // overflow regardless of how tall an expanded card gets.
                SizedBox(
                  width: r.w(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      r.gapH(14),
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.surface,
                          border: Border.all(
                            color: AppColors.centerHeadGradient.colors.last,
                            width: 2,
                          ),
                        ),
                      ),
                      if (i != meals.length - 1) ...[
                        r.gapH(4),
                        Container(
                          width: 2,
                          height: r.h(16),
                          color: AppColors.divider,
                        ),
                      ],
                    ],
                  ),
                ),
                r.gapW(10),
                Expanded(
                  child: _MealCard(
                    r: r,
                    meal: meals[i],
                    progress: computeMealProgress(meals[i], mealLogs, now: now),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// One meal — collapsed shows the streak strip + today status; expanded
/// reveals every field [Meal] carries. Same `AnimatedSize` accordion
/// mechanics as Home Plan's `_TaskCard`.
class _MealCard extends StatefulWidget {
  final Responsive r;
  final Meal meal;
  final MealProgress progress;

  const _MealCard({
    required this.r,
    required this.meal,
    required this.progress,
  });

  @override
  State<_MealCard> createState() => _MealCardState();
}

class _MealCardState extends State<_MealCard> {
  bool _open = false;

  (String, Color) get _todayTag => switch (widget.progress.today) {
    TodayStatus.done => ('Logged today', AppColors.mintGreen),
    TodayStatus.awaitingReview => ('Awaiting review', AppColors.primaryBlue),
    TodayStatus.rejected => ('Rejected — redo', AppColors.softCoral),
    TodayStatus.notDone => ('Not logged yet', AppColors.warmYellow),
  };

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final meal = widget.meal;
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
                      _mealEmoji(meal.mealTime),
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
                                meal.scheduledTime.isEmpty
                                    ? meal.name
                                    : '${meal.name} · ${meal.scheduledTime}',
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
                                  _StreakDot(day: day),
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
                  ? _MealDetail(r: r, meal: meal, progress: progress)
                  : const SizedBox(width: double.infinity),
            ),
          ),
        ],
      ),
    );
  }
}

class _StreakDot extends StatelessWidget {
  final DayProgress day;

  const _StreakDot({required this.day});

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

/// Full field set for one meal, revealed on expand. Every block is
/// conditional on the field actually having content — calories and
/// instructions are omitted rather than shown as `0`/empty, matching the
/// real backend data for every diet plan checked so far.
class _MealDetail extends StatelessWidget {
  final Responsive r;
  final Meal meal;
  final MealProgress progress;

  const _MealDetail({
    required this.r,
    required this.meal,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final scheduleParts = <String>[
      meal.frequency == 'weekly' && meal.daysOfWeek.isNotEmpty
          ? meal.daysOfWeek
                .map((d) => d[0].toUpperCase() + d.substring(1, 3))
                .join(', ')
          : 'daily',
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
                  _ProgressLine(
                    r: r,
                    label: 'Last logged',
                    value: AppDateUtils.timeAgo(progress.lastLoggedAt!),
                  ),
                _ProgressLine(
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

          if ((meal.description ?? '').trim().isNotEmpty)
            ..._block(
              r,
              'Description',
              Text(meal.description!, style: _bodyStyle(r)),
            ),

          if (meal.foods.isNotEmpty)
            ..._block(
              r,
              'Foods',
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: meal.foods
                    .map(
                      (f) => _MiniChip(
                        r: r,
                        text: f.quantity == null || f.quantity!.isEmpty
                            ? f.name
                            : '${f.name} · ${f.quantity}',
                      ),
                    )
                    .toList(),
              ),
            ),

          if ((meal.instructions ?? '').trim().isNotEmpty)
            ..._block(
              r,
              'Instructions',
              Text(meal.instructions!, style: _bodyStyle(r)),
            ),

          if (meal.caloriesApprox > 0)
            ..._block(
              r,
              'Calories',
              Text('${meal.caloriesApprox} kcal', style: _bodyStyle(r)),
            ),

          ..._block(
            r,
            'Schedule',
            Text(scheduleParts.join(' · '), style: _bodyStyle(r)),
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

  // Each field gets its own boxed container — same convention Home
  // Plan's `_TaskDetail._block` already established, so Foods/
  // Instructions/Schedule/Calories can each be individually seen, not run
  // together as bare label+text.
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

class _ProgressLine extends StatelessWidget {
  final Responsive r;
  final String label;
  final String value;
  final Color? valueColor;

  const _ProgressLine({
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

class _MiniChip extends StatelessWidget {
  final Responsive r;
  final String text;

  const _MiniChip({required this.r, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: r.w(8), vertical: r.h(3)),
      decoration: BoxDecoration(
        color: AppColors.surface,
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
