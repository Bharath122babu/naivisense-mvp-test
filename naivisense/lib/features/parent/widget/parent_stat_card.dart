import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';

class ParentStatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final String? subtitle;

  const ParentStatCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    // Icon box: 40-44px/20-22px on mobile, ~48px/24px on tablet, unchanged
    // on desktop. This — not the outer container — was the actual
    // overflow: a fixed 54px icon box (plus its gap) no longer fit once 4
    // cards share a mobile row/grid cell, since it doesn't shrink with the
    // card the way the Expanded text section does.
    final iconBox = Container(
      height: r.w(42, tablet: 48, desktop: 66),
      width: r.w(42, tablet: 48, desktop: 66),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: r.borderRadius(14, tablet: 18, desktop: 20),
      ),
      alignment: Alignment.center,
      child: Icon(icon, color: color, size: r.icon(21, tablet: 24, desktop: 30)),
    );

    final textSection = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: r.sp(28, tablet: 32, desktop: 36),
            fontWeight: FontWeight.bold,
            color: color,
            height: 1,
          ),
        ),

        r.gapH(6),

        // maxLines/ellipsis: this text sits next to a fixed-size icon in a
        // Row (tablet/desktop) or under it in a Column (mobile) — either
        // way it needs a bound so a long title can't push the card wider
        // than its slot instead of wrapping/eliding.
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: r.sp(14, tablet: 15, desktop: 16),
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),

        if (subtitle != null) ...[
          r.gapH(4),

          Text(
            subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: r.sp(12, tablet: 13, desktop: 14),
            ),
          ),
        ],
      ],
    );

    return Container(
      width: double.infinity,
      padding: r.allPadding(18, tablet: 20, desktop: 22),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(20, tablet: 22, desktop: 24),
        border: Border.all(color: AppColors.divider),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      // Mobile: icon above value/title (Column) — the icon and a
      // horizontally-laid-out text section were what didn't fit side by
      // side once mobile moved to a 2-column grid. Tablet/desktop keep
      // the existing icon-beside-text Row, just with tighter spacing on
      // tablet.
      child: r.isMobile
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [iconBox, r.gapH(10), textSection],
            )
          : Row(
              children: [
                iconBox,
                r.gapW(12, tablet: 12, desktop: 16),
                Expanded(child: textSection),
              ],
            ),
    );
  }
}
