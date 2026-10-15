import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import 'section_title.dart';

/// Shared Home Plan / Diet Plan loading state — a static skeleton that
/// reserves roughly the shape of the real card (title bar, status pill,
/// a couple of text lines, a few section blocks) instead of a lone
/// spinner in an otherwise empty box. Deliberately not animated (no
/// shimmer/pulse) — an infinite animation would also never let
/// `pumpAndSettle()` finish in widget tests.
class PlanLoadingSkeleton extends StatelessWidget {
  const PlanLoadingSkeleton({super.key, required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    Widget bar({required double widthFactor, double height = 14}) {
      return FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: widthFactor,
        child: Container(
          height: r.h(height),
          decoration: BoxDecoration(
            color: AppColors.divider,
            borderRadius: BorderRadius.circular(6),
          ),
        ),
      );
    }

    Widget block() {
      return Container(
        width: double.infinity,
        height: r.h(64, tablet: 70, desktop: 76),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: r.borderRadius(12, tablet: 14, desktop: 16),
          border: Border.all(color: AppColors.divider),
        ),
      );
    }

    return ProfileCard(
      title: title,
      icon: icon,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          bar(widthFactor: 0.3, height: 20),
          r.gapH(16),
          bar(widthFactor: 0.9),
          r.gapH(8),
          bar(widthFactor: 0.6),
          r.gapH(20),
          block(),
          r.gapH(12),
          block(),
          r.gapH(12),
          block(),
        ],
      ),
    );
  }
}
