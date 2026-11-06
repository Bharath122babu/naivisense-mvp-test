import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';

/// Semantic button variants for clinical, primary, and destructive actions.
enum AppButtonVariant {
  /// Primary clinical blue action
  primary,

  /// Outlined neutral secondary action
  outlined,

  /// Controlled mint-green secondary confirmation
  mint,

  /// Destructive action for deletion or revoking permissions
  destructive,

  /// Borderless text action
  text,
}

class AppButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool outlined;
  final IconData? icon;
  final AppButtonVariant variant;
  final double? width;

  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.loading = false,
    this.outlined = false,
    this.icon,
    this.variant = AppButtonVariant.primary,
    this.width,
  });

  /// Convenient constructor for destructive actions (e.g. Delete, Revoke)
  const AppButton.destructive({
    super.key,
    required this.label,
    this.onPressed,
    this.loading = false,
    this.icon,
    this.width,
  })  : outlined = false,
        variant = AppButtonVariant.destructive;

  /// Convenient constructor for secondary mint actions (e.g. Approve, Mark Done)
  const AppButton.mint({
    super.key,
    required this.label,
    this.onPressed,
    this.loading = false,
    this.icon,
    this.width,
  })  : outlined = false,
        variant = AppButtonVariant.mint;

  @override
  Widget build(BuildContext context) {
    // Resolve effective variant with backward compatibility for `outlined` flag
    final effectiveVariant = outlined ? AppButtonVariant.outlined : variant;

    Color backgroundColor;
    Color foregroundColor;
    BorderSide? borderSide;

    switch (effectiveVariant) {
      case AppButtonVariant.primary:
        backgroundColor = AppColors.primaryBlue;
        foregroundColor = Colors.white;
        borderSide = null;
        break;
      case AppButtonVariant.outlined:
        backgroundColor = Colors.transparent;
        foregroundColor = AppColors.primaryBlue;
        borderSide = const BorderSide(color: AppColors.controlBorder, width: 1.0);
        break;
      case AppButtonVariant.mint:
        backgroundColor = AppColors.mintGreen;
        foregroundColor = Colors.white;
        borderSide = null;
        break;
      case AppButtonVariant.destructive:
        backgroundColor = AppColors.softCoral;
        foregroundColor = Colors.white;
        borderSide = null;
        break;
      case AppButtonVariant.text:
        backgroundColor = Colors.transparent;
        foregroundColor = AppColors.primaryBlue;
        borderSide = null;
        break;
    }

    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final content = AnimatedSwitcher(
      duration: disableAnimations ? Duration.zero : AppDuration.fast,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: Row(
        key: ValueKey<bool>(loading),
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (loading) ...[
            SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: foregroundColor,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
          ] else if (icon != null) ...[
            Icon(icon, size: AppIconSize.md, color: foregroundColor),
            const SizedBox(width: AppSpacing.xs),
          ],
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'NaiviIntro',
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: foregroundColor,
              ),
            ),
          ),
        ],
      ),
    );

    final style = ButtonStyle(
      mouseCursor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
      ),
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: borderSide ?? BorderSide.none,
        ),
      ),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return effectiveVariant == AppButtonVariant.outlined ||
                  effectiveVariant == AppButtonVariant.text
              ? Colors.transparent
              : backgroundColor.withValues(alpha: 0.5);
        }
        return backgroundColor;
      }),
      foregroundColor: WidgetStateProperty.all(foregroundColor),
      elevation: const WidgetStatePropertyAll(0),
    );

    Widget button;
    if (effectiveVariant == AppButtonVariant.outlined) {
      button = OutlinedButton(
        style: style,
        onPressed: loading ? null : onPressed,
        child: content,
      );
    } else if (effectiveVariant == AppButtonVariant.text) {
      button = TextButton(
        style: style,
        onPressed: loading ? null : onPressed,
        child: content,
      );
    } else {
      button = ElevatedButton(
        style: style,
        onPressed: loading ? null : onPressed,
        child: content,
      );
    }

    if (width != null) {
      button = SizedBox(width: width, child: button);
    }

    return Semantics(
      button: true,
      enabled: !loading && onPressed != null,
      liveRegion: loading,
      child: button,
    );
  }
}
