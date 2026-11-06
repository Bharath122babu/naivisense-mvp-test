import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/responsive.dart';
import 'account_menu.dart';
import 'brand_logo.dart';

/// Standardized clinical application top bar supporting responsive layouts,
/// clear page hierarchy, accessible back navigation, and integrated account actions.
class AppTopBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String? subtitle;
  final Widget? leading;
  final bool showBackButton;
  final VoidCallback? onBack;
  final List<Widget>? actions;
  final bool showAccountMenu;
  final bool showBrandLogo;
  final Color? backgroundColor;
  final bool centerTitle;
  final PreferredSizeWidget? bottom;

  const AppTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.showBackButton = true,
    this.onBack,
    this.actions,
    this.showAccountMenu = true,
    this.showBrandLogo = false,
    this.backgroundColor,
    this.centerTitle = false,
    this.bottom,
  });

  @override
  Size get preferredSize => Size.fromHeight(
        kToolbarHeight +
            (subtitle != null ? 12.0 : 0.0) +
            (bottom?.preferredSize.height ?? 0.0),
      );

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final canPop = Navigator.of(context).canPop();
    final effectiveShowBack = showBackButton && canPop;
    final toolbarHeight = kToolbarHeight + (subtitle != null ? 12.0 : 0.0);

    Widget? effectiveLeading = leading;
    if (effectiveLeading == null) {
      if (effectiveShowBack) {
        effectiveLeading = IconButton(
          tooltip: 'Back',
          icon: Icon(
            Icons.arrow_back_rounded,
            size: r.icon(20, tablet: 22, desktop: 24),
            color: AppColors.textPrimary,
          ),
          onPressed: onBack ?? () => Navigator.of(context).maybePop(),
        );
      } else if (showBrandLogo) {
        effectiveLeading = const Padding(
          padding: EdgeInsets.only(left: AppSpacing.md),
          child: Center(child: BrandLogo(size: 28)),
        );
      }
    }

    final effectiveActions = <Widget>[
      if (actions != null) ...actions!,
      if (showAccountMenu) const AccountMenu(),
      const SizedBox(width: AppSpacing.xs),
    ];

    Widget titleContent;
    if (subtitle == null) {
      titleContent = Text(
        title,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              fontSize: r.sp(18, tablet: 20, desktop: 22),
            ),
      );
    } else {
      titleContent = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: centerTitle
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Text(
            title,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                  fontSize: r.sp(16, tablet: 18, desktop: 20),
                ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle!,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: r.sp(12, tablet: 13, desktop: 14),
                ),
          ),
        ],
      );
    }

    return AppBar(
      toolbarHeight: toolbarHeight,
      backgroundColor: backgroundColor ?? AppColors.surface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: centerTitle,
      leading: effectiveLeading,
      automaticallyImplyLeading: false,
      title: titleContent,
      actions: effectiveActions,
      bottom: bottom != null
          ? bottom
          : const PreferredSize(
              preferredSize: Size.fromHeight(1.0),
              child: Divider(
                height: 1.0,
                thickness: 1.0,
                color: AppColors.divider,
              ),
            ),
    );
  }
}
