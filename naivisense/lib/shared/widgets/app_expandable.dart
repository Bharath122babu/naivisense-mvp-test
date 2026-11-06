import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import 'app_card.dart';

/// A polished, accessible expandable section for clinical notes, records, and forms.
///
/// Features:
/// - Smooth 220ms height transition using [CurvedAnimation].
/// - Smooth rotating chevron indicator.
/// - Full reduced-motion accessibility bypass via [MediaQuery.disableAnimationsOf].
/// - Follows clinical [AppCard] surface design.
class AppExpandable extends StatefulWidget {
  final Widget title;
  final Widget? subtitle;
  final Widget? leading;
  final Widget child;
  final bool initiallyExpanded;
  final ValueChanged<bool>? onExpansionChanged;
  final EdgeInsetsGeometry? headerPadding;
  final EdgeInsetsGeometry? contentPadding;
  final AppCardVariant variant;
  final Color? accentColor;

  const AppExpandable({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    required this.child,
    this.initiallyExpanded = false,
    this.onExpansionChanged,
    this.headerPadding,
    this.contentPadding,
    this.variant = AppCardVariant.outlined,
    this.accentColor,
  });

  @override
  State<AppExpandable> createState() => _AppExpandableState();
}

class _AppExpandableState extends State<AppExpandable>
    with SingleTickerProviderStateMixin {
  late bool _isExpanded;
  late final AnimationController _controller;
  late final Animation<double> _heightFactor;
  late final Animation<double> _iconRotation;

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.initiallyExpanded;
    _controller = AnimationController(
      duration: AppDuration.standard,
      vsync: this,
    );
    final curve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _heightFactor = _controller.drive(curve);
    _iconRotation = Tween<double>(begin: 0.0, end: 0.5).animate(curve);

    if (_isExpanded) {
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTap() {
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    setState(() {
      _isExpanded = !_isExpanded;
      if (_isExpanded) {
        if (disableAnimations) {
          _controller.value = 1.0;
        } else {
          _controller.forward();
        }
      } else {
        if (disableAnimations) {
          _controller.value = 0.0;
        } else {
          _controller.reverse();
        }
      }
      widget.onExpansionChanged?.call(_isExpanded);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      variant: widget.variant,
      accentColor: widget.accentColor,
      padding: EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            expanded: _isExpanded,
            child: InkWell(
              onTap: _handleTap,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: Padding(
                padding: widget.headerPadding ??
                    const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                child: Row(
                  children: [
                    if (widget.leading != null) ...[
                      widget.leading!,
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          widget.title,
                          if (widget.subtitle != null) ...[
                            const SizedBox(height: AppSpacing.xxs),
                            widget.subtitle!,
                          ],
                        ],
                      ),
                    ),
                    RotationTransition(
                      turns: _iconRotation,
                      child: const Icon(
                        Icons.keyboard_arrow_down,
                        size: AppIconSize.md,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          ClipRect(
            child: AnimatedBuilder(
              animation: _controller.view,
              builder: (context, child) {
                return Align(
                  alignment: Alignment.centerLeft,
                  heightFactor: _heightFactor.value,
                  child: child,
                );
              },
              child: Padding(
                padding: widget.contentPadding ??
                    const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Divider(color: AppColors.divider, height: 1.0),
                    const SizedBox(height: AppSpacing.sm),
                    widget.child,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
