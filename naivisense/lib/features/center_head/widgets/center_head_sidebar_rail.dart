import 'package:flutter/material.dart';
import 'package:naivisense/shared/widgets/brand_logo.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';

/// The hover-to-expand icon rail from the "Center Head Dashboard
/// Concepts" canvas (Concept 2, upgraded) — collapsed to
/// [collapsedWidth] (icons only) at rest, expanding to [expandedWidth]
/// on hover to reveal labels. Driven by a single [AnimationController]
/// (not several independent implicit `Animated*` widgets racing each
/// other) so the width morph and each label's reveal are one
/// coordinated, smooth motion: a Material-style "emphasized" easing
/// curve on the width, and every label fading/sliding in with a slight
/// per-row stagger (top row first) rather than all popping in at once.
///
/// Purely presentational: it takes the same 6 real actions the old
/// AppBar exposed as plain callbacks (matching `QuickActionsSection`'s
/// existing callback-injection pattern) rather than reaching into
/// `ref`/routing itself, so the screen wires the exact same
/// `onPressed` bodies the AppBar used, unchanged.
///
/// The caller is responsible for positioning this as a floating
/// overlay (e.g. a `Stack`/`Positioned` with the content's left inset
/// fixed at [collapsedWidth]) — this widget only animates its own
/// width, it never asks its parent to reflow around it.
///
/// On a touch-only tablet, `MouseRegion` never fires (no mouse to
/// hover with), so hover alone left the rail permanently collapsed —
/// every item still had a `Tooltip` and was individually tappable, but
/// there was no way to actually see the labels. Tablet (`r.isTablet`)
/// therefore also gets a tap-to-toggle: tapping anywhere on the rail
/// that isn't already one of the real nav rows (the background behind
/// them) expands or collapses it, driven through the same
/// [_controller] as hover — so it's the same smooth width/label
/// animation either way, never an abrupt show/hide. Tapping a nav row
/// directly still fires its real action immediately, exactly as on
/// desktop; only the shared background layer toggles. Desktop keeps
/// hover-only, unchanged.
class CenterHeadSidebarRail extends StatefulWidget {
  static const double collapsedWidth = 76.0;
  static const double expandedWidth = 240.0;

  final String userName;
  final VoidCallback onCalendar;
  final VoidCallback onPayments;
  final VoidCallback onVerificationQueue;
  final VoidCallback onNotifications;
  final VoidCallback onSettings;
  final VoidCallback onProfile;
  final VoidCallback onLogout;

  const CenterHeadSidebarRail({
    super.key,
    required this.userName,
    required this.onCalendar,
    required this.onPayments,
    required this.onVerificationQueue,
    required this.onNotifications,
    required this.onSettings,
    required this.onProfile,
    required this.onLogout,
  });

  @override
  State<CenterHeadSidebarRail> createState() => _CenterHeadSidebarRailState();
}

class _CenterHeadSidebarRailState extends State<CenterHeadSidebarRail>
    with SingleTickerProviderStateMixin {
  // Total rows that take part in the staggered label reveal, in the
  // order they appear — used only to spread each row's start point
  // across the front of the timeline (see _labelProgress).
  static const int _rowCount = 9; // brand + 6 nav items + profile + logout

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
    reverseDuration: const Duration(milliseconds: 260),
  );
  late final Animation<double> _width = CurvedAnimation(
    parent: _controller,
    // Material's "emphasized" easing — accelerates gently then settles
    // with a soft overshoot-free deceleration, which reads as noticeably
    // smoother than a plain ease-out for a width/size morph like this.
    curve: Curves.easeInOutCubicEmphasized,
  );

  // One live Animation per row, each just `_controller` re-timed through
  // its own `Interval` — built ONCE (not per build()) so every row keeps
  // ticking correctly for the whole animation. This — not a plain
  // `double` recomputed inside `build()` — is what actually made the
  // previous version visibly stick/lag: a value read once at build time
  // and then frozen inside a subtree `AnimatedBuilder` was caching as
  // its unchanging `child`, so the labels never moved again after the
  // very first frame of the hover. Each `_RevealFade` below listens to
  // its own entry here directly, independent of `State.build()`.
  late final List<Animation<double>> _labelReveal = List.generate(
    _rowCount,
    (i) => CurvedAnimation(
      parent: _controller,
      curve: Interval((i / _rowCount) * 0.45, 1.0, curve: Curves.easeOut),
    ),
  );

  // Not just "hovering" any more — tablet also drives this via tap (see
  // the class doc comment) — but the name stays close to its original
  // meaning since hover is still exactly how desktop sets it.
  bool _expanded = false;

  void _setExpanded(bool value) {
    if (_expanded == value) return;
    setState(() => _expanded = value);
    if (value) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final accent = AppColors.centerHeadGradient.colors.first;

    return MouseRegion(
      onEnter: (_) => _setExpanded(true),
      onExit: (_) => _setExpanded(false),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final width =
              CenterHeadSidebarRail.collapsedWidth +
              (CenterHeadSidebarRail.expandedWidth -
                      CenterHeadSidebarRail.collapsedWidth) *
                  _width.value;

          return Container(
            width: width,
            clipBehavior: Clip.hardEdge,
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border(right: BorderSide(color: AppColors.divider)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: .12 * _controller.value,
                  ),
                  blurRadius: 28,
                  offset: const Offset(8, 0),
                ),
              ],
            ),
            child: child,
          );
        },
        // Content is fixed at the EXPANDED width and simply gets
        // clipped by the animating outer width — this is what makes
        // the reveal read as "growing into" the labels rather than
        // the labels reflowing/wrapping mid-animation. `OverflowBox` is
        // required here, not just a `SizedBox`: a `Container` with an
        // explicit `width` imposes a TIGHT constraint matching that
        // width on its child, which would otherwise force this content
        // to actually shrink while collapsed — not just get visually
        // clipped — squeezing every row's label into zero width and
        // overflowing. `OverflowBox` ignores that incoming constraint
        // so the content really is 240px, with the excess hidden by
        // the parent's own `Clip.hardEdge` while collapsed.
        child: OverflowBox(
          minWidth: CenterHeadSidebarRail.expandedWidth,
          maxWidth: CenterHeadSidebarRail.expandedWidth,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: CenterHeadSidebarRail.expandedWidth,
            child: Stack(
              children: [
                // Tablet only: a tap anywhere on the rail that isn't
                // already one of the real nav rows below (they sit on
                // top and win the hit test for their own bounds)
                // toggles expanded/collapsed through the same
                // `_controller` the hover path uses, so it's the
                // identical smooth animation either way — never an
                // instant show/hide. Desktop doesn't need this (it
                // always has a mouse), so it isn't even in the tree.
                if (r.isTablet)
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _setExpanded(!_expanded),
                      child: const SizedBox.expand(),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.symmetric(vertical: r.h(22)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          r.w(12),
                          0,
                          r.w(12),
                          r.h(18),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                gradient: AppColors.centerHeadGradient,
                                borderRadius: r.borderRadius(9),
                              ),
                              child: const BrandLogo(size: 30, radius: 9),
                            ),
                            r.gapW(11),
                            Expanded(
                              child: _RevealFade(
                                animation: _labelReveal[0],
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'NaiviSense',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: r.sp(15),
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      'Centre Head',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: r.sp(11),
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      _RailItem(
                        icon: Icons.dashboard_outlined,
                        label: 'Dashboard',
                        active: true,
                        animation: _labelReveal[1],
                        r: r,
                      ),
                      _RailItem(
                        icon: Icons.calendar_month_outlined,
                        label: 'Google Calendar',
                        onTap: widget.onCalendar,
                        animation: _labelReveal[2],
                        r: r,
                      ),
                      _RailItem(
                        icon: Icons.payments_outlined,
                        label: 'Payments',
                        onTap: widget.onPayments,
                        animation: _labelReveal[3],
                        r: r,
                      ),
                      _RailItem(
                        icon: Icons.fact_check_outlined,
                        label: 'Verification Queue',
                        onTap: widget.onVerificationQueue,
                        animation: _labelReveal[4],
                        r: r,
                      ),
                      _RailItem(
                        icon: Icons.notifications_outlined,
                        label: 'Notifications',
                        onTap: widget.onNotifications,
                        animation: _labelReveal[5],
                        r: r,
                      ),
                      _RailItem(
                        icon: Icons.settings_outlined,
                        label: 'Settings',
                        onTap: widget.onSettings,
                        animation: _labelReveal[6],
                        r: r,
                      ),

                      const Spacer(),

                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: r.w(12)),
                        child: Container(height: 1, color: AppColors.divider),
                      ),
                      r.gapH(6),

                      Tooltip(
                        message: 'My Profile',
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: widget.onProfile,
                            borderRadius: r.borderRadius(10),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: r.w(12),
                                vertical: r.h(8),
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 52,
                                    child: CircleAvatar(
                                      radius: r.avatar(16),
                                      backgroundColor: accent.withValues(
                                        alpha: .15,
                                      ),
                                      child: Text(
                                        widget.userName.trim().isNotEmpty
                                            ? widget.userName
                                                  .trim()[0]
                                                  .toUpperCase()
                                            : '?',
                                        style: TextStyle(
                                          color: accent,
                                          fontWeight: FontWeight.bold,
                                          fontSize: r.sp(12.5),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: _RevealFade(
                                      animation: _labelReveal[7],
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            widget.userName.trim().isEmpty
                                                ? 'Centre Head'
                                                : widget.userName.trim(),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: r.sp(12.5),
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.textPrimary,
                                            ),
                                          ),
                                          Text(
                                            'My Profile',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: r.sp(10.5),
                                              color: AppColors.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),

                      _RailItem(
                        icon: Icons.logout,
                        label: 'Logout',
                        onTap: widget.onLogout,
                        animation: _labelReveal[8],
                        r: r,
                        color: AppColors.softCoral,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades + slides its child in as [animation] rises — used for every
/// label so nothing readable is visible while the rail is still
/// narrower than the fixed-width content it's clipping. Listens to
/// [animation] directly through its own `AnimatedBuilder`, rather than
/// taking a plain `double` computed by an ancestor's `build()` — that
/// was the actual bug behind the rail feeling laggy/stuck: a value
/// read once when the ancestor happened to rebuild, then frozen for
/// the rest of the animation because it lived inside a subtree the
/// width `AnimatedBuilder` was caching as its unchanging `child`. Only
/// this tiny `Opacity`/`Transform.translate` wrapper rebuilds on every
/// tick — the actual `child` (the real label `Text`, `Material`,
/// `InkWell`) stays cached and untouched, so 9 rows animating at once
/// stays cheap.
class _RevealFade extends StatelessWidget {
  final Animation<double> animation;
  final Widget child;

  const _RevealFade({required this.animation, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final t = animation.value.clamp(0.0, 1.0);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(-8 * (1 - t), 0),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

class _RailItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Animation<double> animation;
  final Responsive r;
  final bool active;
  final VoidCallback? onTap;
  final Color? color;

  const _RailItem({
    required this.icon,
    required this.label,
    required this.animation,
    required this.r,
    this.active = false,
    this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.centerHeadGradient.colors.first;
    final fg = color ?? (active ? accent : AppColors.textSecondary);
    final labelFg = color ?? (active ? accent : AppColors.textPrimary);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: r.w(12), vertical: r.h(2)),
      child: Tooltip(
        message: label,
        waitDuration: const Duration(milliseconds: 500),
        child: Material(
          color: active ? accent.withValues(alpha: .10) : Colors.transparent,
          borderRadius: r.borderRadius(10),
          child: InkWell(
            onTap: onTap,
            borderRadius: r.borderRadius(10),
            child: SizedBox(
              height: r.h(44),
              child: Row(
                children: [
                  SizedBox(
                    width: 52,
                    child: Icon(icon, size: r.icon(18), color: fg),
                  ),
                  Expanded(
                    child: _RevealFade(
                      animation: animation,
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: r.sp(13.5),
                          fontWeight: active
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: labelFg,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
