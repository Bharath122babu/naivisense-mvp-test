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

class AppCard extends StatefulWidget {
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
  State<AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<AppCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = widget.radius ?? AppRadius.lg;
    final borderRadius = BorderRadius.circular(effectiveRadius);

    Color backgroundColor;
    List<BoxShadow>? shadows;
    Border? border;

    final isInteractive = widget.onTap != null;
    final hovered = isInteractive && _isHovered;

    switch (widget.variant) {
      case AppCardVariant.outlined:
        backgroundColor = widget.color ?? AppColors.surface;
        shadows = hovered ? AppShadows.subtle : null;
        border = Border.all(
          color: hovered
              ? (widget.accentColor ?? AppColors.primaryBlue.withValues(alpha: 0.4))
              : (widget.borderSide?.color ?? AppColors.divider),
          width: widget.borderSide?.width ?? 1.0,
        );
        break;
      case AppCardVariant.elevated:
        backgroundColor = widget.color ?? AppColors.surface;
        shadows = hovered ? AppShadows.elevated : AppShadows.card;
        border = Border.all(
          color: widget.borderSide?.color ?? AppColors.divider.withValues(alpha: 0.5),
          width: widget.borderSide?.width ?? 1.0,
        );
        break;
      case AppCardVariant.filled:
        backgroundColor = widget.color ?? AppColors.card;
        shadows = hovered ? AppShadows.subtle : null;
        border = widget.borderSide != null
            ? Border.all(color: widget.borderSide!.color, width: widget.borderSide!.width)
            : (hovered ? Border.all(color: AppColors.controlBorder, width: 1.0) : null);
        break;
      case AppCardVariant.clinical:
        backgroundColor = widget.color ?? AppColors.surface;
        shadows = hovered ? AppShadows.card : AppShadows.subtle;
        final indicator = widget.accentColor ?? AppColors.primaryBlue;
        border = Border(
          left: BorderSide(color: indicator, width: hovered ? 5.0 : 4.0),
          top: BorderSide(color: hovered ? AppColors.controlBorder : AppColors.divider, width: 1.0),
          right: BorderSide(color: hovered ? AppColors.controlBorder : AppColors.divider, width: 1.0),
          bottom: BorderSide(color: hovered ? AppColors.controlBorder : AppColors.divider, width: 1.0),
        );
        break;
    }

    final mediaQuery = MediaQuery.of(context);
    final disableAnimations = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final screenWidth = mediaQuery.size.width;

    Widget cardContent = LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : screenWidth;
        final defaultPadding = (availableWidth * 0.04).clamp(12.0, 16.0);

        return Padding(
          padding: widget.padding ?? EdgeInsets.all(defaultPadding),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: availableWidth),
            child: widget.child,
          ),
        );
      },
    );

    if (widget.onTap != null) {
      cardContent = InkWell(
        onTap: widget.onTap,
        borderRadius: borderRadius,
        splashColor: AppColors.primaryBlue.withValues(alpha: 0.06),
        highlightColor: AppColors.primaryBlue.withValues(alpha: 0.03),
        child: cardContent,
      );
    }

    Widget container = AnimatedContainer(
      duration: disableAnimations || !isInteractive
          ? Duration.zero
          : AppDuration.fast,
      curve: Curves.easeOutCubic,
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

    if (isInteractive) {
      return MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        cursor: SystemMouseCursors.click,
        child: container,
      );
    }

    return container;
  }
}
