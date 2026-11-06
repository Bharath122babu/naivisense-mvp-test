import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';

/// Distinct card styling variants suitable for clinical records, forms, and metrics.
enum AppCardVariant {
  /// Default clean clinical card: white surface with subtle border
  outlined,

  /// Subtle soft shadow elevation for standout interactive containers
  elevated,

  /// Neutral filled background (`#F4F6F9`) ideal for secondary stats or grouped settings
  filled,

  /// Clinical record card featuring a subtle colored leading indicator border
  clinical,
}

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final Color? color;
  final AppCardVariant variant;
  final Color? accentColor;
  final double? radius;
  final BorderSide? borderSide;

  const AppCard({
    super.key,
    required this.child,
    this.padding,
    this.onTap,
    this.color,
    this.variant = AppCardVariant.outlined,
    this.accentColor,
    this.radius,
    this.borderSide,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = radius ?? AppRadius.lg;
    final borderRadius = BorderRadius.circular(effectiveRadius);

    Color backgroundColor;
    List<BoxShadow>? shadows;
    Border? border;

    switch (variant) {
      case AppCardVariant.outlined:
        backgroundColor = color ?? AppColors.surface;
        shadows = null;
        border = Border.all(
          color: borderSide?.color ?? AppColors.divider,
          width: borderSide?.width ?? 1.0,
        );
        break;
      case AppCardVariant.elevated:
        backgroundColor = color ?? AppColors.surface;
        shadows = AppShadows.card;
        border = Border.all(
          color: borderSide?.color ?? AppColors.divider.withValues(alpha: 0.5),
          width: borderSide?.width ?? 1.0,
        );
        break;
      case AppCardVariant.filled:
        backgroundColor = color ?? AppColors.card;
        shadows = null;
        border = borderSide != null ? Border.all(color: borderSide!.color, width: borderSide!.width) : null;
        break;
      case AppCardVariant.clinical:
        backgroundColor = color ?? AppColors.surface;
        shadows = AppShadows.subtle;
        final indicator = accentColor ?? AppColors.primaryBlue;
        border = Border(
          left: BorderSide(color: indicator, width: 4.0),
          top: BorderSide(color: AppColors.divider, width: 1.0),
          right: BorderSide(color: AppColors.divider, width: 1.0),
          bottom: BorderSide(color: AppColors.divider, width: 1.0),
        );
        break;
    }

    final mediaQuery = MediaQuery.of(context);
    final screenWidth = mediaQuery.size.width;

    Widget cardContent = LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : screenWidth;
        final defaultPadding = (availableWidth * 0.04).clamp(12.0, 16.0);

        return Padding(
          padding: padding ?? EdgeInsets.all(defaultPadding),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: availableWidth),
            child: child,
          ),
        );
      },
    );

    if (onTap != null) {
      cardContent = InkWell(
        onTap: onTap,
        borderRadius: borderRadius,
        splashColor: AppColors.primaryBlue.withValues(alpha: 0.06),
        highlightColor: AppColors.primaryBlue.withValues(alpha: 0.03),
        child: cardContent,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: borderRadius,
        boxShadow: shadows,
        border: border,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: cardContent,
      ),
    );
  }
}
