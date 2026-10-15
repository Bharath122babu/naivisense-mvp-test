import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/diet_plan.dart';

class MealCard extends StatelessWidget {
  const MealCard({super.key, required this.meal});

  final Meal meal;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Container(
      margin: EdgeInsets.only(bottom: r.h(2)),
      padding: EdgeInsets.all(r.w(4)),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider.withValues(alpha: .6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          /// ================= TIME + MEAL =================
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: r.w(3),
                  vertical: r.h(.5),
                ),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  meal.scheduledTime,
                  style: TextStyle(
                    color: AppColors.primaryBlue,
                    fontWeight: FontWeight.bold,
                    fontSize: r.sp(12),
                  ),
                ),
              ),

              r.gapW(12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      meal.name,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: r.sp(16),
                      ),
                    ),

                    r.gapH(.3),

                    Text(
                      meal.mealTime,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: r.sp(12),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          if ((meal.description ?? '').isNotEmpty) ...[
            r.gapH(1.5),
            Text(
              meal.description!,
              style: TextStyle(
                fontSize: r.sp(13),
                color: AppColors.textSecondary,
              ),
            ),
          ],

          /// ================= FOODS =================
          if (meal.foods.isNotEmpty) ...[
            r.gapH(2),

            Text(
              "Foods",
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: r.sp(13)),
            ),

            r.gapH(.8),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: meal.foods.map((food) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlue.withValues(alpha: .08),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Text(
                    food.quantity == null || food.quantity!.isEmpty
                        ? food.name
                        : "${food.name} • ${food.quantity}",
                  ),
                );
              }).toList(),
            ),
          ],

          /// ================= INSTRUCTIONS =================
          if ((meal.instructions ?? '').isNotEmpty) ...[
            r.gapH(2),

            Text(
              "Instructions",
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: r.sp(13)),
            ),

            r.gapH(.6),

            Text(
              meal.instructions!,
              style: TextStyle(
                fontSize: r.sp(12),
                color: AppColors.textSecondary,
              ),
            ),
          ],

          r.gapH(2),

          Divider(color: AppColors.divider),

          r.gapH(1),

          Wrap(
            spacing: r.w(5),
            runSpacing: r.h(.7),
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.repeat,
                    size: 16,
                    color: AppColors.primaryBlue,
                  ),
                  r.gapW(5),
                  Flexible(
                    child: Text(
                      meal.frequency,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: r.sp(12)),
                    ),
                  ),
                ],
              ),

              if (meal.daysOfWeek.isNotEmpty)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.calendar_month,
                      size: 16,
                      color: Colors.green,
                    ),
                    r.gapW(5),
                    Flexible(
                      child: Text(
                        meal.daysOfWeek.join(", "),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: r.sp(12)),
                      ),
                    ),
                  ],
                ),

              if (meal.caloriesApprox > 0)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.local_fire_department,
                      size: 16,
                      color: Colors.orange,
                    ),
                    r.gapW(5),
                    Flexible(
                      child: Text(
                        "${meal.caloriesApprox} kcal",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: r.sp(12)),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}
