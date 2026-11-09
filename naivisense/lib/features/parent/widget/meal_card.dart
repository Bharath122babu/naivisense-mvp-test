import 'package:flutter/material.dart';

import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/diet_plan.dart';

/// One meal, collapsed to name/time/calories by default — expand to see
/// foods (with quantity), any per-meal instructions, and how often it
/// recurs. Built on Flutter's own `ExpansionTile` rather than a custom
/// expand/collapse implementation.
///
/// Previously always fully expanded and only showed each food's name —
/// `Food.quantity` and `Meal.caloriesApprox`/`instructions` were already
/// fetched by `DietPlanModel` but never rendered anywhere. Same data,
/// just no longer dropped.
class MealCard extends StatelessWidget {
  const MealCard({super.key, required this.meal, required this.r});

  final Meal meal;
  final Responsive r;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.only(bottom: r.h(8)),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: r.borderRadius(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        // ExpansionTile's default divider lines don't fit this card's
        // borderless look — drop them without touching the app's global
        // theme (scoped to just this widget via a local Theme override).
        data: Theme.of(context).copyWith(
          dividerColor: Colors.transparent,
          listTileTheme: const ListTileThemeData(
            contentPadding: EdgeInsets.zero,
          ),
        ),
        // `ExpansionTile` renders an internal `ListTile` + `InkWell`, which
        // paint onto the nearest `Material` ancestor. The `Container` above
        // decorates directly (no `Material` in between), which is exactly
        // what triggers "ListTile background color or ink splashes may be
        // invisible". `MaterialType.transparency` fixes the Material
        // hierarchy without painting anything itself, so the card's own
        // background/design is unchanged.
        child: Material(
          type: MaterialType.transparency,
          child: ExpansionTile(
            key: PageStorageKey('meal/${meal.mealId}'),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            tilePadding: r.symmetricPadding(horizontal: 12, vertical: 2),
            childrenPadding: EdgeInsets.fromLTRB(r.w(12), 0, r.w(12), r.h(12)),
            leading: Icon(
              Icons.restaurant,
              size: r.icon(18),
              color: AppColors.primaryBlue,
            ),
            title: Text(
              meal.name,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: r.sp(13)),
            ),
            subtitle: Text(
              [
                if (meal.scheduledTime.trim().isNotEmpty) meal.scheduledTime,
                if (meal.caloriesApprox > 0) '~${meal.caloriesApprox} kcal',
              ].join(' · '),
              style: TextStyle(
                color: AppColors.primaryBlue,
                fontSize: r.sp(11),
              ),
            ),
            children: [
              if ((meal.description ?? '').trim().isNotEmpty) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    meal.description!,
                    style: TextStyle(
                      fontSize: r.sp(12),
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                r.gapH(8),
              ],

              if (meal.foods.isNotEmpty)
                ...meal.foods.map(
                  (food) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('•  '),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              style: TextStyle(
                                fontSize: r.sp(12),
                                color: AppColors.textPrimary,
                              ),
                              children: [
                                TextSpan(text: food.name),
                                if ((food.quantity ?? '').trim().isNotEmpty)
                                  TextSpan(
                                    text: '  —  ${food.quantity}',
                                    style: TextStyle(
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              if ((meal.instructions ?? '').trim().isNotEmpty) ...[
                r.gapH(8),
                Container(
                  width: double.infinity,
                  padding: r.allPadding(10),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: r.borderRadius(8),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: r.icon(14),
                        color: AppColors.textSecondary,
                      ),
                      r.gapW(6),
                      Expanded(
                        child: Text(
                          meal.instructions!,
                          style: TextStyle(
                            fontSize: r.sp(11.5),
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
