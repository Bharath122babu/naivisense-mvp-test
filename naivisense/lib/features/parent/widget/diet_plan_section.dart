import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/features/parent/widget/active_badge.dart';
import 'package:naivisense/features/parent/widget/bullet_item.dart';
import 'package:naivisense/features/parent/widget/meal_card.dart';
import 'package:naivisense/features/parent/widget/simple_section.dart';
import '../../../data/models/diet_plan.dart';
import '../../../shared/widgets/state_widgets.dart' as sw;

class DietPlanSection extends StatelessWidget {
  const DietPlanSection({super.key, required this.dietPlan});

  final AsyncValue<DietPlanModel?> dietPlan;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return dietPlan.when(
      skipLoadingOnReload: true,
      loading: () => const sw.ClinicalSectionSkeleton(
        title: 'Diet Plan',
        icon: Icons.restaurant_outlined,
      ),

      error: (error, stack) =>
          sw.AppErrorState.fromException(error),

      data: (plan) {
        if (plan == null) {
          return sw.AppEmptyState.noPlans(compact: true);
        }

        return _buildPlan(r, plan);
      },
    );
  }

  Widget _buildPlan(Responsive r, DietPlanModel plan) {
    final meals = [...plan.meals];

    meals.sort((a, b) {
      return _timeToMinutes(
        a.scheduledTime,
      ).compareTo(_timeToMinutes(b.scheduledTime));
    });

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
                  Icons.restaurant_outlined,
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

          if ((plan.description ?? '').trim().isNotEmpty) ...[
            r.gapH(12),

            Text(
              plan.description!,
              style: TextStyle(
                fontSize: r.sp(13),
                color: AppColors.textSecondary,
                height: 1.45,
              ),
            ),
          ],

          if (meals.isNotEmpty) ...[
            r.gapH(18),

            Text(
              'Daily Meals',
              style: TextStyle(
                fontSize: r.sp(14, tablet: 15, desktop: 16),
                fontWeight: FontWeight.w700,
              ),
            ),

            r.gapH(10),

            ...meals.map((meal) => MealCard(meal: meal, r: r)),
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
              children: plan.dos
                  .map((item) => BulletItem(text: item.description))
                  .toList(),
            ),
          ],

          if (plan.donts.isNotEmpty) ...[
            r.gapH(18),

            SimpleSection(
              title: "Don'ts",
              icon: Icons.cancel_outlined,
              children: plan.donts
                  .map((item) => BulletItem(text: item.description))
                  .toList(),
            ),
          ],

          if (plan.safety.isNotEmpty) ...[
            r.gapH(18),

            SimpleSection(
              title: 'Safety',
              icon: Icons.shield_outlined,
              children: plan.safety
                  .map((item) => BulletItem(text: item.description))
                  .toList(),
            ),
          ],

          // Structured caregiver guidance — already returned by the
          // diet-plan API (`caregiver_instructions`) but never rendered
          // anywhere in the app until now.
          if (plan.caregiverInstructions != null) ...[
            for (final MapEntry(key: title, value: items)
                in {
                  'Communication': plan.caregiverInstructions!.communication,
                  'Reward system': plan.caregiverInstructions!.rewardSystem,
                  'Routine support': plan.caregiverInstructions!.routineSupport,
                  'What to watch for': plan.caregiverInstructions!.observationPoints,
                }.entries)
              if (items.isNotEmpty) ...[
                r.gapH(18),
                SimpleSection(
                  title: title,
                  icon: Icons.family_restroom_outlined,
                  children: items.map((text) => BulletItem(text: text)).toList(),
                ),
              ],
          ],
        ],
      ),
    );
  }

  int _timeToMinutes(String time) {
    try {
      final parts = time.trim().split(':');

      if (parts.length != 2) return 9999;

      return int.parse(parts[0]) * 60 + int.parse(parts[1]);
    } catch (_) {
      return 9999;
    }
  }

  Widget _message(Responsive r, IconData icon, String text) {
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
