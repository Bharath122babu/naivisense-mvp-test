import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/responsive.dart';

/// Semantic toast alert types for user feedback.
enum AppToastType {
  error,
  success,
  info,
}

/// A transient, self-dismissing notification anchored near the top-left of
/// the screen — the app's replacement for `ScaffoldMessenger.showSnackBar`
/// wherever a transient alert needs to reach the user.
///
/// Inserts directly into the app's root `Overlay` so it renders reliably
/// above dialogs, bottom sheets, and nested navigators.
class AppToast {
  AppToast._();

  static _ToastHandle? _current;

  /// Shows an error toast with [message].
  static void showError(BuildContext context, String message) {
    show(context, message: message, type: AppToastType.error);
  }

  /// Shows a success toast with [message] for completed operations.
  static void showSuccess(BuildContext context, String message) {
    show(context, message: message, type: AppToastType.success);
  }

  /// Shows an informational toast with [message].
  static void showInfo(BuildContext context, String message) {
    show(context, message: message, type: AppToastType.info);
  }

  static void show(
    BuildContext context, {
    required String message,
    AppToastType type = AppToastType.error,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    // Dismiss whatever's currently showing to avoid stacking bursts
    _current?.dismissImmediately();

    final handle = _ToastHandle();
    _current = handle;

    late final OverlayEntry entry;

    entry = OverlayEntry(
      builder: (_) => _AppToastCard(
        message: message,
        type: type,
        onRequestClose: handle.dismissImmediately,
        onFinished: () {
          if (identical(_current, handle)) _current = null;
          if (entry.mounted) entry.remove();
        },
        registerCloseNow: (closeNow) => handle._closeNow = closeNow,
      ),
    );

    overlay.insert(entry);
  }
}

/// Bridges `AppToast.show` to the card's close animation.
class _ToastHandle {
  VoidCallback? _closeNow;
  void dismissImmediately() => _closeNow?.call();
}

class _AppToastCard extends StatefulWidget {
  const _AppToastCard({
    required this.message,
    required this.type,
    required this.onRequestClose,
    required this.onFinished,
    required this.registerCloseNow,
  });

  final String message;
  final AppToastType type;
  final VoidCallback onRequestClose;
  final VoidCallback onFinished;
  final ValueChanged<VoidCallback> registerCloseNow;

  @override
  State<_AppToastCard> createState() => _AppToastCardState();
}

class _AppToastCardState extends State<_AppToastCard>
    with TickerProviderStateMixin {
  static const _enterDuration = Duration(milliseconds: 260);
  static const _lifeDuration = Duration(seconds: 5);
  static const _exitDuration = Duration(milliseconds: 220);

  late final AnimationController _transition;
  late final AnimationController _life;
  late final Animation<Offset> _slide;
  late final Animation<double> _fade;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    widget.registerCloseNow(_startExit);

    _transition = AnimationController(vsync: this, duration: _enterDuration);
    _life = AnimationController(vsync: this, duration: _lifeDuration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _startExit();
      });

    final curve = CurvedAnimation(parent: _transition, curve: Curves.easeOutCubic);
    _slide = Tween<Offset>(
      begin: const Offset(0, -0.2),
      end: Offset.zero,
    ).animate(curve);
    _fade = Tween<double>(begin: 0, end: 1).animate(curve);

    final reduceMotion = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;

    if (reduceMotion) {
      _transition.value = 1;
    } else {
      _transition.forward();
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _life.forward();
    });
  }

  void _startExit() {
    if (_closing) return;
    _closing = true;
    _life.stop();

    final reduceMotion = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;

    _transition
        .animateBack(0, duration: reduceMotion ? Duration.zero : _exitDuration)
        .whenComplete(widget.onFinished);
  }

  @override
  void dispose() {
    _closing = true;
    _transition.dispose();
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final topInset = MediaQuery.of(context).padding.top;
    final cardWidth = r.isMobile
        ? (r.screenWidth - 32).clamp(0, 420).toDouble()
        : r.w(0, tablet: 380, desktop: 400);

    return Positioned(
      top: topInset + r.h(12, tablet: 16, desktop: 20),
      left: r.w(16, tablet: 24, desktop: 28),
      child: FadeTransition(
        opacity: _fade,
        child: SlideTransition(
          position: _slide,
          child: Material(
            color: Colors.transparent,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: cardWidth),
              child: _ToastBody(
                message: widget.message,
                type: widget.type,
                life: _life,
                onClose: widget.onRequestClose,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToastBody extends StatelessWidget {
  const _ToastBody({
    required this.message,
    required this.type,
    required this.life,
    required this.onClose,
  });

  final String message;
  final AppToastType type;
  final Animation<double> life;
  final VoidCallback onClose;

  Color get _accent => switch (type) {
    AppToastType.error => AppColors.error,
    AppToastType.success => AppColors.success,
    AppToastType.info => AppColors.primaryBlue,
  };

  IconData get _icon => switch (type) {
    AppToastType.error => Icons.error_outline_rounded,
    AppToastType.success => Icons.check_circle_outline_rounded,
    AppToastType.info => Icons.info_outline_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: _accent.withValues(alpha: .25)),
        boxShadow: AppShadows.elevated,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              r.w(14, tablet: 16),
              r.h(12, tablet: 14),
              r.w(10, tablet: 12),
              r.h(12, tablet: 14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.xxs + 2),
                  decoration: BoxDecoration(
                    color: _accent.withValues(alpha: .12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _icon,
                    color: _accent,
                    size: r.icon(18, tablet: 19),
                  ),
                ),
                r.gapW(AppSpacing.sm),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      message,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'NaiviIntro',
                        fontSize: r.sp(13.5, tablet: 14),
                        height: 1.3,
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Dismiss message',
                  onPressed: onClose,
                  icon: const Icon(Icons.close_rounded, size: AppIconSize.md),
                  color: AppColors.textSecondary,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                ),
              ],
            ),
          ),
          AnimatedBuilder(
            animation: life,
            builder: (context, _) => LinearProgressIndicator(
              value: 1 - life.value,
              minHeight: 2.5,
              backgroundColor: _accent.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation<Color>(_accent),
            ),
          ),
        ],
      ),
    );
  }
}
