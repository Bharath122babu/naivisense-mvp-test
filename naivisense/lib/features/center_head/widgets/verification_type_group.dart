import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:naivisense/data/repositories/verification_repository.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import 'verification_row_card.dart';

/// One type section of the Grouped Review Board (Home Task / Diet /
/// Attendance) — an icon+label+count header, then the group's rows laid
/// out `crossAxisCount`-wide (1 on mobile, 2 on tablet, 1 — used inside
/// a desktop column — on desktop; the screen decides the count per
/// breakpoint, this widget just lays out whatever count it's given).
class VerificationTypeGroup extends StatelessWidget {
  final String logType; // home | diet | attendance
  final List<VerificationItem> items;
  final String Function(String childId) childName;
  final int crossAxisCount;

  const VerificationTypeGroup({
    super.key,
    required this.logType,
    required this.items,
    required this.childName,
    this.crossAxisCount = 1,
  });

  (IconData, Color, String) get _typeMeta => switch (logType) {
    'home' => (Icons.home_outlined, AppColors.primaryBlue, 'Home Task'),
    'diet' => (Icons.restaurant_outlined, AppColors.mintGreen, 'Diet'),
    _ => (Icons.event_available_outlined, AppColors.warmYellow, 'Attendance'),
  };

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final (icon, color, label) = _typeMeta;

    return Container(
      width: double.infinity,
      padding: r.allPadding(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.divider),
        borderRadius: r.borderRadius(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: r.w(28, tablet: 30, desktop: 30),
                height: r.w(28, tablet: 30, desktop: 30),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .14),
                  borderRadius: r.borderRadius(9),
                ),
                child: Icon(
                  icon,
                  size: r.icon(15, tablet: 16, desktop: 16),
                  color: color,
                ),
              ),
              r.gapW(8),
              Text(
                label,
                style: TextStyle(
                  fontSize: r.sp(14, tablet: 14.5, desktop: 14.5),
                  fontWeight: FontWeight.w700,
                ),
              ),
              r.gapW(8),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: r.w(8, tablet: 9, desktop: 9),
                  vertical: r.h(2, tablet: 3, desktop: 3),
                ),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: r.borderRadius(7),
                ),
                child: Text(
                  '${items.length}',
                  style: TextStyle(
                    fontSize: r.sp(11, tablet: 11.5, desktop: 11.5),
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          r.gapH(10, tablet: 12, desktop: 12),
          if (crossAxisCount <= 1)
            Column(
              children: [
                for (final item in items) ...[
                  VerificationRowCard(
                    key: ValueKey(item.id),
                    item: item,
                    childName: childName(item.childId),
                  ),
                  if (item != items.last) r.gapH(8),
                ],
              ],
            )
          else
            // Masonry, not a fixed-height grid — a row's height varies
            // (collapsed vs. expanded-for-remarks vs. resolved-with-
            // remarks), the same reason the old flat queue used
            // `MasonryGridView` for its multi-column layout.
            MasonryGridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: r.w(10, tablet: 10, desktop: 10),
              mainAxisSpacing: r.h(8, tablet: 8, desktop: 8),
              itemCount: items.length,
              itemBuilder: (context, index) => VerificationRowCard(
                key: ValueKey(items[index].id),
                item: items[index],
                childName: childName(items[index].childId),
              ),
            ),
        ],
      ),
    );
  }
}
