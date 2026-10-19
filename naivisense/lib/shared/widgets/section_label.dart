import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';

/// Shared section label supporting both `label` and `text` parameter names.
class SectionLabel extends StatelessWidget {
  final String text;
  final TextStyle? style;

  const SectionLabel({
    super.key,
    String? label,
    String? text,
    this.style,
  }) : text = (label ?? text) ?? '';

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Text(
      text,
      style: style ??
          Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
            fontSize: r.sp(15, tablet: 16, desktop: 17),
          ),
    );
  }
}
