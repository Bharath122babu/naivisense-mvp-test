import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';

class HorizontalOptions extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;
  final double? spacing;

  const HorizontalOptions({
    super.key,
    required this.title,
    required this.icon,
    required this.children,
    this.spacing,
  });

  @override
  Widget build(BuildContext context) {
    final ui = Responsive(context);

    return Padding(
      padding: EdgeInsets.only(bottom: ui.sh(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // No explicit size — inherits the wizard-wide 18px ambient
              // `iconTheme` set by `CompactEnrollmentFieldTheme`. Was
              // `ui.sIcon(ui.isMobile ? 18 : 10)`: `sIcon` scales
              // uncapped with screen width (unlike `ssp`'s own
              // `.clamp(0.90, 1.25)`), so at desktop widths this grew to
              // ~33px — visibly larger than every other icon in the
              // wizard, which is exactly why Steps 4/5/6 (the only
              // steps built from this widget) looked oversized next to
              // the rest.
              Icon(icon, color: AppColors.primaryBlue),

              SizedBox(width: ui.w(6, tablet: 7, desktop: 8)),

              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: ui.sp(14, tablet: 15, desktop: 16),
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),

          SizedBox(height: ui.sh(10)),

          Wrap(
            spacing: spacing ?? ui.sw(8),
            runSpacing: ui.sh(8),
            crossAxisAlignment: WrapCrossAlignment.center,
            children: children,
          ),
        ],
      ),
    );
  }
}
