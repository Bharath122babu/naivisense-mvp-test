import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/responsive.dart';

/// Kind of toast — only `error` is wired up anywhere today, but the type
/// exists so a `success`/`info` variant can be added later without a new
/// widget.
enum AppToastType { error }

/// A transient, self-dismissing notification anchored near the top-left of
/// the screen — the app's replacement for `ScaffoldMessenger.showSnackBar`
/// wherever a **transient error** (not a persistent inline form error) needs
/// to reach the user. The boundary: persistent `state.error` boxes on forms
/// are left alone on purpose, this is only for one-off "that action failed"
/// notifications.
///
/// Not `ScaffoldMessenger`-based (so it doesn't require a `Scaffold`
/// ancestor and always renders above dialogs/bottom sheets/nested
/// navigators) — it inserts directly into the app's root `Overlay`.
class AppToast {
  AppToast._();

  static _ToastHandle? _current;

  /// Shows an error toast with [message]. If one is already showing, it is
  /// dismissed immediately and replaced rather than stacking a second one
  /// on top — a burst of near-simultaneous failures (e.g. several providers
  /// failing to load at once) should read as one notification, not a
  /// pile-up.
  static void showError(BuildContext context, String message) {
    show(context, message: message, type: AppToastType.error);
  }

  static void show(
    BuildContext context, {
    required String message,
    AppToastType type = AppToastType.error,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    // Dismiss whatever's currently showing. Its handle was fully wired up
    // in an earlier frame (it can only exist here if its own `_AppToastCard`
    // already built), so this is always safe to call synchronously.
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

/// Bridges `AppToast.show` (called before the card's `State` exists) to the
/// card's own close animation (wired up once its `initState` runs, on the
/// next frame). `dismissImmediately` before that point is a safe no-op —
/// there is nothing on screen yet to dismiss.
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

  /// Called by the manual close (×) tap — routed back through `AppToast`'s
  /// handle so a second `show()` call can also trigger it.
  final VoidCallback onRequestClose;

  /// Called once the exit animation finishes — removes this card's
  /// `OverlayEntry` from the tree.
  final VoidCallback onFinished;

  /// Registered once, during `initState`, so `AppToast.show` can obtain a
  /// handle that closes *this* card without a `GlobalKey`.
  final ValueChanged<VoidCallback> registerCloseNow;

  @override
  State<_AppToastCard> createState() => _AppToastCardState();
}

class _AppToastCardState extends State<_AppToastCard>
    with TickerProviderStateMixin {
  static const _enterDuration = Duration(milliseconds: 260);
  static const _lifeDuration = Duration(seconds: 5);
  static const _exitDuration = Duration(milliseconds: 220);

  late final AnimationController _transition; // 0 = hidden, 1 = shown
  late final AnimationController _life; // 1 -> 0 over the visible window
  late final Animation<Offset> _slide;
  late final Animation<double> _fade;
  bool _closing = false;

  @override
  void initState() {
    super.initState();

    _transition = AnimationController(vsync: this, duration: _enterDuration);
    _life = AnimationController(vsync: this, duration: _lifeDuration);

    _slide = Tween<Offset>(
      begin: const Offset(-0.06, -0.4),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _transition, curve: Curves.easeOutCubic));
    _fade = CurvedAnimation(parent: _transition, curve: Curves.easeOut);

    _life.addStatusListener((status) {
      if (status == AnimationStatus.completed) _startExit();
    });

    widget.registerCloseNow(_startExit);

    final reduceMotion = WidgetsBinding
            .instance.platformDispatcher.accessibilityFeatures.disableAnimations;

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
            .instance.platformDispatcher.accessibilityFeatures.disableAnimations;

    _transition
        .animateBack(0, duration: reduceMotion ? Duration.zero : _exitDuration)
        .whenComplete(widget.onFinished);
  }

  @override
  void dispose() {
    // Guards `_startExit` against firing after this — e.g. this card was
    // torn down by something other than its own exit animation (the whole
    // screen navigated away), yet `AppToast._current` still points at this
    // instance's now-stale close handle. Without this, a later `show()`
    // call replacing it would call into a disposed AnimationController.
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
      };

  IconData get _icon => switch (type) {
        AppToastType.error => Icons.error_outline_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _accent.withValues(alpha: .25)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .12),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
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
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: _accent.withValues(alpha: .12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(_icon, color: _accent, size: r.icon(18, tablet: 19)),
                ),
                r.gapW(10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      message,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: r.sp(13.5, tablet: 14),
                        height: 1.3,
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                InkWell(
                  onTap: onClose,
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      size: r.icon(16, tablet: 17),
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // The depleting line: reaching empty and the toast dismissing are
          // the same event — `life` (the animation this bar renders) is the
          // exact animation whose completion triggers the exit transition.
          AnimatedBuilder(
            animation: life,
            builder: (context, _) => Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: life.value.clamp(0.0, 1.0),
                child: Container(height: 3, color: _accent),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
