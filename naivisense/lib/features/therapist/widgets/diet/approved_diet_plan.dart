import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/diet_plan.dart';
import 'package:naivisense/features/therapist/widgets/child/plan_top_actions.dart';
import 'package:naivisense/features/therapist/widgets/child/section_heading.dart';
import 'package:naivisense/features/therapist/widgets/child/section_title.dart';
import 'package:naivisense/features/therapist/widgets/diet/info_card.dart';
import 'package:naivisense/features/therapist/widgets/diet/instruction_tile.dart';
import 'package:naivisense/features/therapist/widgets/diet/meal_card.dart';

enum DietPlanStatus { pending, approved }

class ApprovedDietPlan extends ConsumerWidget {
  const ApprovedDietPlan({
    super.key,
    required this.child,
    required this.plan,
    this.status = DietPlanStatus.approved,
    this.loading = false,
    this.onApprove,
    this.onRegenerate,
    this.onEdit,
  });

  final ChildModel child;
  final DietPlanModel plan;

  /// Read-only render is shared by the pending-draft view (Approve/
  /// Regenerate) and the approved view (Edit icon) — same visual
  /// language, matching Home Plan's `HomePlanReadOnlyView`.
  final DietPlanStatus status;
  final bool loading;
  final VoidCallback? onApprove;
  final VoidCallback? onRegenerate;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);

    final meals = [...plan.meals];

    const mealOrder = {'breakfast': 1, 'snack': 2, 'lunch': 3, 'dinner': 4};

    int timeToMinutes(String time) {
      try {
        final parts = time.trim().split(':');

        if (parts.length != 2) return 9999;

        final hour = int.parse(parts[0]);
        final minute = int.parse(parts[1]);

        return hour * 60 + minute;
      } catch (_) {
        return 9999;
      }
    }

    meals.sort((a, b) {
      final hasTimeA = a.scheduledTime.trim().isNotEmpty;
      final hasTimeB = b.scheduledTime.trim().isNotEmpty;

      if (hasTimeA && hasTimeB) {
        return timeToMinutes(
          a.scheduledTime,
        ).compareTo(timeToMinutes(b.scheduledTime));
      }

      if (hasTimeA) return -1;
      if (hasTimeB) return 1;

      return (mealOrder[a.mealTime.toLowerCase()] ?? 99).compareTo(
        mealOrder[b.mealTime.toLowerCase()] ?? 99,
      );
    });

    final isPending = status == DietPlanStatus.pending;

    return ProfileCard(
      title: 'Diet Chart',
      icon: Icons.restaurant_outlined,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: r.maxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _StatusBadge(pending: isPending),

              r.gapH(12),

              // Regenerate always at the top; Edit joins it once approved
              // — same shared widget/placement Home Plan uses.
              PlanTopActions(
                loading: loading,
                onRegenerate: onRegenerate,
                onEdit: !isPending ? onEdit : null,
              ),

              r.gapH(16, tablet: 18, desktop: 20),

              // =====================================================
              // HEADER
              // =====================================================
              _buildHeader(context, ref, r, meals.length),

              r.gapH(16, tablet: 18, desktop: 20),

              // =====================================================
              // THERAPIST NOTES
              // =====================================================
              if ((plan.description ?? '').trim().isNotEmpty) ...[
                _buildNotesCard(context, r),

                r.gapH(20, tablet: 24, desktop: 28),
              ],

              // =====================================================
              // GENERAL GUIDELINES
              // =====================================================
              if (plan.generalGuidelines.isNotEmpty) ...[
                SectionHeading(
                  icon: Icons.lightbulb_outline,
                  title: 'General Guidelines',
                ),

                r.gapH(10, tablet: 12, desktop: 14),

                _buildInfoGrid(
                  r: r,
                  children: plan.generalGuidelines
                      .map(
                        (g) => InfoCard(
                          title: g.title.isEmpty ? 'Guideline' : g.title,
                          description: g.description,
                        ),
                      )
                      .toList(),
                ),

                r.gapH(20, tablet: 24, desktop: 28),
              ],

              // =====================================================
              // DAILY MEAL PLAN
              // =====================================================
              SectionHeading(
                icon: Icons.restaurant_menu,
                title: 'Daily Meal Plan',
              ),

              r.gapH(10, tablet: 12, desktop: 14),

              _buildMealsGrid(r: r, meals: meals),

              r.gapH(20, tablet: 24, desktop: 28),

              // =====================================================
              // DO'S AND DON'TS
              // =====================================================
              if (plan.dos.isNotEmpty || plan.donts.isNotEmpty) ...[
                _buildDoDontSection(context, r),

                r.gapH(20, tablet: 24, desktop: 28),
              ],

              // =====================================================
              // CAREGIVER INSTRUCTIONS
              // =====================================================
              if (plan.caregiverInstructions != null) ...[
                SectionHeading(
                  icon: Icons.family_restroom,
                  title: 'Caregiver Instructions',
                ),

                r.gapH(10, tablet: 12, desktop: 14),

                _buildCaregiverInstructions(context, r),

                r.gapH(20, tablet: 24, desktop: 28),
              ],

              // =====================================================
              // SAFETY
              // =====================================================
              if (plan.safety.isNotEmpty) ...[
                SectionHeading(
                  icon: Icons.health_and_safety_outlined,
                  title: 'Safety',
                ),

                r.gapH(10, tablet: 12, desktop: 14),

                _buildInfoGrid(
                  r: r,
                  children: plan.safety
                      .map(
                        (g) => InfoCard(
                          title: g.title.isEmpty ? 'Safety' : g.title,
                          description: g.description,
                          icon: Icons.warning_amber_rounded,
                          iconColor: Colors.orange,
                        ),
                      )
                      .toList(),
                ),
              ],

              // Approve lives at the BOTTOM, deliberately separate from
              // Regenerate/Edit at the top — a therapist reviewing the
              // full generated plan ends the review with the approval
              // action, not with it competing for attention up front.
              if (isPending && onApprove != null) ...[
                r.gapH(20, tablet: 24, desktop: 28),
                _buildApproveButton(r),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildApproveButton(Responsive r) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: loading ? null : onApprove,
        icon: loading
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.check),
        label: Text(loading ? 'Approving...' : 'Approve'),
      ),
    );
  }

  // =========================================================
  // HEADER
  // =========================================================

  Widget _buildHeader(
    BuildContext context,
    WidgetRef ref,
    Responsive r,
    int mealCount,
  ) {
    final infoPills = Wrap(
      spacing: r.w(8, tablet: 10, desktop: 12),
      runSpacing: r.h(8, tablet: 10, desktop: 10),
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _InfoPill(
          r: r,
          icon: Icons.calendar_today_outlined,
          label:
              '${AppDateUtils.formatDate(plan.startDate)} → '
              '${AppDateUtils.formatDate(plan.endDate)}',
        ),

        if ((plan.timezone ?? '').trim().isNotEmpty)
          _InfoPill(r: r, icon: Icons.language_outlined, label: plan.timezone!),

        _InfoPill(
          r: r,
          icon: Icons.restaurant_outlined,
          label: '$mealCount Meals',
          highlight: true,
        ),
      ],
    );

    return infoPills;
  }

  // =========================================================
  // THERAPIST NOTES
  // =========================================================

  Widget _buildNotesCard(BuildContext context, Responsive r) {
    return Container(
      width: double.infinity,
      padding: r.allPadding(14, tablet: 16, desktop: 18),
      decoration: BoxDecoration(
        color: AppColors.primaryBlue.withValues(alpha: 0.05),
        borderRadius: r.borderRadius(12, tablet: 14, desktop: 16),
        border: Border.all(
          color: AppColors.primaryBlue.withValues(alpha: 0.12),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: r.allPadding(8, tablet: 9, desktop: 10),
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withValues(alpha: 0.10),
              borderRadius: r.borderRadius(10),
            ),
            child: Icon(
              Icons.notes_outlined,
              color: AppColors.primaryBlue,
              size: r.icon(18, tablet: 20, desktop: 20),
            ),
          ),

          r.gapW(10, tablet: 12, desktop: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Therapist Notes',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: r.sp(13, tablet: 14, desktop: 15),
                  ),
                ),

                r.gapH(5, desktop: 6),

                Text(
                  plan.description ?? '',
                  style: TextStyle(
                    fontSize: r.sp(12, tablet: 13, desktop: 13),
                    height: 1.45,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // MEALS GRID
  // =========================================================

  Widget _buildMealsGrid({required Responsive r, required List<Meal> meals}) {
    if (meals.isEmpty) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isTwoColumn =
            r.isDesktop || (r.isTablet && constraints.maxWidth >= 650);

        if (!isTwoColumn) {
          return Column(
            children: [
              for (int i = 0; i < meals.length; i++) ...[
                MealCard(meal: meals[i]),

                if (i != meals.length - 1) r.gapH(10, tablet: 12, desktop: 14),
              ],
            ],
          );
        }

        final spacing = r.w(10, tablet: 14, desktop: 16);

        final cardWidth = (constraints.maxWidth - spacing) / 2;

        return Wrap(
          spacing: spacing,
          runSpacing: r.h(10, tablet: 12, desktop: 14),
          children: meals
              .map(
                (meal) => SizedBox(
                  width: cardWidth,
                  child: MealCard(meal: meal),
                ),
              )
              .toList(),
        );
      },
    );
  }
  // =========================================================
  // INFO GRID
  // =========================================================

  Widget _buildInfoGrid({
    required Responsive r,
    required List<Widget> children,
  }) {
    if (children.isEmpty) {
      return const SizedBox.shrink();
    }

    if (r.isMobile) {
      return Column(
        children: children
            .map(
              (child) => Padding(
                padding: EdgeInsets.only(bottom: r.h(8)),
                child: child,
              ),
            )
            .toList(),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth >= 650 ? 2 : 1;

        if (crossAxisCount == 1) {
          return Column(
            children: children
                .map(
                  (child) => Padding(
                    padding: EdgeInsets.only(bottom: r.h(8)),
                    child: child,
                  ),
                )
                .toList(),
          );
        }

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: children.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: r.w(10, tablet: 14, desktop: 16),
            mainAxisSpacing: r.h(8, tablet: 10, desktop: 12),
            childAspectRatio: 3.2,
          ),
          itemBuilder: (context, index) {
            return children[index];
          },
        );
      },
    );
  }

  // =========================================================
  // DO'S AND DON'TS
  // =========================================================

  Widget _buildDoDontSection(BuildContext context, Responsive r) {
    final doSection = _buildRecommendationColumn(
      r: r,
      title: "Do's",
      icon: Icons.check_circle_outline,
      items: plan.dos,
      emptyTitle: 'Recommendation',
      cardIcon: Icons.check_circle,
      cardIconColor: Colors.green,
    );

    final dontSection = _buildRecommendationColumn(
      r: r,
      title: "Don'ts",
      icon: Icons.cancel_outlined,
      items: plan.donts,
      emptyTitle: 'Avoid',
      cardIcon: Icons.cancel,
      cardIconColor: Colors.red,
    );

    if (r.isDesktop && plan.dos.isNotEmpty && plan.donts.isNotEmpty) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: doSection),

          r.gapW(16, desktop: 20),

          Expanded(child: dontSection),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (plan.dos.isNotEmpty) doSection,

        if (plan.dos.isNotEmpty && plan.donts.isNotEmpty) r.gapH(20),

        if (plan.donts.isNotEmpty) dontSection,
      ],
    );
  }

  Widget _buildRecommendationColumn({
    required Responsive r,
    required String title,
    required IconData icon,
    required List items,
    required String emptyTitle,
    required IconData cardIcon,
    required Color cardIconColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeading(icon: icon, title: title),

        r.gapH(10, tablet: 12, desktop: 14),

        ...items.map(
          (item) => Padding(
            padding: EdgeInsets.only(bottom: r.h(8, tablet: 10, desktop: 10)),
            child: InfoCard(
              title: item.title.isEmpty ? emptyTitle : item.title,
              description: item.description,
              icon: cardIcon,
              iconColor: cardIconColor,
            ),
          ),
        ),
      ],
    );
  }

  // =========================================================
  // CAREGIVER INSTRUCTIONS
  // =========================================================

  Widget _buildCaregiverInstructions(BuildContext context, Responsive r) {
    final instructions = [
      InstructionTile(
        title: 'Communication',
        values: plan.caregiverInstructions?.communication ?? [],
      ),

      InstructionTile(
        title: 'Reward System',
        values: plan.caregiverInstructions?.rewardSystem ?? [],
      ),

      InstructionTile(
        title: 'Routine Support',
        values: plan.caregiverInstructions?.routineSupport ?? [],
      ),

      InstructionTile(
        title: 'Observation Points',
        values: plan.caregiverInstructions?.observationPoints ?? [],
      ),
    ];

    if (r.isMobile) {
      return Column(
        children: instructions
            .map(
              (tile) => Padding(
                padding: EdgeInsets.only(bottom: r.h(8)),
                child: tile,
              ),
            )
            .toList(),
      );
    }

    // Two columns, each row sized to its own tallest tile — not a
    // GridView with a fixed `childAspectRatio`, which gave every tile the
    // same rigid height regardless of how much instruction text it
    // actually held and overflowed as soon as real (multi-line, multi-
    // item) content didn't fit that guessed box. Row spacing comes from
    // each `InstructionTile`'s own bottom margin, matching the mobile
    // Column branch above.
    final columnGap = SizedBox(width: r.w(10, tablet: 14, desktop: 16));

    return Column(
      children: [
        for (var i = 0; i < instructions.length; i += 2)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: instructions[i]),
              if (i + 1 < instructions.length) ...[
                columnGap,
                Expanded(child: instructions[i + 1]),
              ],
            ],
          ),
      ],
    );
  }
}

// ===========================================================
// STATUS BADGE — matches Home Plan's `HomePlanReadOnlyView` shape.
// ===========================================================

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.pending});

  final bool pending;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final color = pending ? AppColors.warmYellow : AppColors.mintGreen;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: r.w(10), vertical: r.h(5)),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            pending ? Icons.hourglass_top : Icons.check_circle,
            size: r.icon(13),
            color: pending ? const Color(0xFF8A6414) : const Color(0xFF14664A),
          ),
          r.gapW(5),
          Text(
            pending ? 'Pending Approval' : 'Approved',
            style: TextStyle(
              color: pending ? const Color(0xFF8A6414) : const Color(0xFF14664A),
              fontWeight: FontWeight.w600,
              fontSize: r.sp(11.5),
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================
// INFO PILL
// ===========================================================

class _InfoPill extends StatelessWidget {
  const _InfoPill({
    required this.r,
    required this.icon,
    required this.label,
    this.highlight = false,
  });

  final Responsive r;
  final IconData icon;
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final Color color = highlight ? AppColors.primaryBlue : AppColors.textSecondary;

    return Container(
      padding: r.symmetricPadding(
        horizontal: 10,
        vertical: 6,
        horizontalTablet: 11,
        horizontalDesktop: 12,
        verticalTablet: 7,
        verticalDesktop: 7,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: r.borderRadius(20, tablet: 22, desktop: 24),
        border: Border.all(color: color.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: r.icon(15, tablet: 16, desktop: 17), color: color),

          r.gapW(6, tablet: 7, desktop: 8),

          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: r.sp(11, tablet: 11.5, desktop: 12),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
