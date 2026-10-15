import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:naivisense/core/utils/string_utils.dart';
import 'package:naivisense/data/models/child.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';

/// Mobile: "Seamless Band" — identity (back/name/age/severity/diagnosis)
/// and the tab dock painted as **one** continuous gradient `Container`,
/// matching the real Claude Design reference (`NaiviSense B2
/// Parent.dc.html`, screen 3c: one gradient element containing the
/// status bar, identity row, *and* the tab-button row as children — not
/// two adjacent same-colored blocks). No stat cards, no badge — this
/// hero represents child identity only. No rounded corners on mobile
/// either: a flat, edge-to-edge native app-bar surface. The child's name
/// is a single `Positioned`+`Text` sitting beside the back button at
/// every scroll position — only its font size steps down on collapse
/// (Large-Title Morph simplifies to this once name and arrow always
/// share one row), never a second crossfading copy. Tablet/desktop-
/// adjacent sizes keep the previous collapsing-gradient hero
/// (`_buildTabletHero`) and its own separate tab sheet, untouched — this
/// correction pass was mobile-only, and tablet's own vertical tab rail
/// already lives on desktop (`_DesktopChildRail`), matching the
/// reference's desktop pattern.
///
/// `ChildHeroAppBar` now takes `tabs` (used only by the mobile path,
/// which renders the real `TabBar` itself) instead of the previous
/// `totalSessions`/`openAlerts` (removed along with the stat strip).
class ChildHeroAppBar extends StatelessWidget {
  final ChildModel child;
  final List<Tab> tabs;

  const ChildHeroAppBar({super.key, required this.child, required this.tabs});

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return SliverPersistentHeader(
      pinned: true,
      delegate: _ChildHeroDelegate(child: child, r: r, tabs: tabs),
    );
  }
}

/// One plain clinical meta line for the mobile identity row — age,
/// severity, and up to 2 diagnoses, dot-separated, with a "+N" tail for
/// any diagnoses beyond the first 2 (e.g. "8 years · Mild · Dyslexia,
/// ADHD +1" for 3 diagnoses). No pills, no chips — a single `Text`.
/// Reuses the same "show 2, +N beyond that" cap the previous chip
/// layout used, just rendered as text instead of boxes.
String _mobileMetaLine(ChildModel child, String severityLabel) {
  final diagnoses = child.diagnosis;
  final parts = <String>[
    '${child.ageYears} years',
    severityLabel,
    ...diagnoses.take(2),
  ];
  final line = parts.join(' · ');
  return diagnoses.length > 2 ? '$line +${diagnoses.length - 2}' : line;
}

class _ChildHeroDelegate extends SliverPersistentHeaderDelegate {
  final ChildModel child;
  final Responsive r;
  final List<Tab> tabs;

  const _ChildHeroDelegate({
    required this.child,
    required this.r,
    required this.tabs,
  });

  // Mobile only — tablet's own sizing further down keeps its historical
  // values untouched.
  static const double _tabRowHeight = 46;
  // Shorter than before on both ends — no more Admin View row to fit,
  // and the name/meta are denser now that the name sits beside the
  // arrow instead of on its own row below it.
  double get _identityCollapsedMobile => r.h(52);
  double get _identityExpandedMobile => r.h(74);

  // A + C hybrid identity row: the back button is a wrapped rounded-
  // square chip and a first-initial avatar sits at the trailing end —
  // the avatar sized a bit larger than the back chip so it reads as the
  // more prominent of the two, both sitting beside the name.
  static const double _backChipSize = 34;
  static const double _backChipRadius = 9;
  static const double _avatarSize = 36;
  static const double _iconNameGap = 10;
  static const double _avatarGap = 8;

  @override
  double get minExtent => r.isMobile
      ? _identityCollapsedMobile + _tabRowHeight
      : r.h(58, tablet: 62);

  @override
  double get maxExtent => r.isMobile
      ? _identityExpandedMobile + _tabRowHeight
      : r.h(180, tablet: 172);

  (String, Color) get _severity => switch (child.severity) {
    'mild' => ('Mild', AppColors.mintGreen),
    'moderate' => ('Moderate', AppColors.warmYellow),
    'severe' => ('Severe', AppColors.softCoral),
    _ => ('Unknown', Colors.grey),
  };

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final currentExtent = (maxExtent - shrinkOffset).clamp(
      minExtent,
      maxExtent,
    );
    // 0 = fully expanded, 1 = fully collapsed.
    final t = ((maxExtent - currentExtent) / (maxExtent - minExtent)).clamp(
      0.0,
      1.0,
    );
    // Mobile is a flat, edge-to-edge native app-bar surface — no rounded
    // corners at any scroll position. Tablet keeps its own rounded-when-
    // expanded look, unchanged.
    final cornerRadius = r.isMobile ? 0.0 : lerpDouble(24, 0, t)!;

    return Container(
      // Kept from the previous widget — the "gradient ends in a rounded
      // bottom edge, not a flat cut" regression check now only applies
      // to tablet. Spans identity *and* the tab row on mobile, one
      // gradient.
      key: const Key('heroGradientClip'),
      height: currentExtent,
      decoration: BoxDecoration(
        gradient: AppColors.centerHeadGradient,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(cornerRadius),
          bottomRight: Radius.circular(cornerRadius),
        ),
        boxShadow: t > 0.5
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .18),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: ClipRect(
        child: r.isMobile
            ? _buildMobile(t, currentExtent)
            : _buildTabletHero(t),
      ),
    );
  }

  /// Seamless Band: identity content and the tab bar share this one
  /// gradient `Container` (no separate sliver, no white gap). The tab
  /// row sits at a fixed height at the bottom and never fades — it's
  /// meant to always be reachable — while everything above it (name,
  /// meta line) responds to scroll. The back button never fades either,
  /// so the collapsed bar always reads "back + name".
  ///
  /// Name and back button share one row at every scroll position (no
  /// Admin View badge to share the row with any more) — the name is
  /// pinned at a fixed horizontal position just past the arrow, so
  /// collapsing is only ever a font-size step plus a small compensating
  /// vertical nudge to keep it optically centered against the
  /// fixed-position arrow, not a large translate across the header.
  Widget _buildMobile(double t, double currentExtent) {
    final (severityLabel, _) = _severity;
    final expandedOpacity = (1 - t * 2).clamp(0.0, 1.0);
    final identityHeight = currentExtent - _tabRowHeight;

    final nameLeft = r.horizontalPadding + _backChipSize + _iconNameGap;
    final nameRight = r.horizontalPadding + _avatarSize + _avatarGap;
    final nameFontSize = lerpDouble(19, 16, t)!;

    // The whole identity block (name, plus — when expanded — the meta
    // line beneath it) is vertically centered inside the available
    // header space (between the top of the header and the tab dock),
    // not pinned to the top of it. Computed straight from
    // `identityHeight` rather than hand-picked top offsets, so it stays
    // centered smoothly through the whole collapse instead of just at
    // the two endpoints.
    const metaLineHeight = 12 * 1.2;
    const nameMetaGap = 3.0;
    final nameLineHeight = nameFontSize * 1.2;
    // Meta's contribution shrinks to 0 as it fades out, so the block
    // being centered smoothly narrows from "name + gap + meta" down to
    // just "name".
    final blockHeight =
        nameLineHeight + (1 - t) * (nameMetaGap + metaLineHeight);
    final nameTop = (identityHeight - blockHeight) / 2;
    final metaTop = nameTop + nameLineHeight + nameMetaGap;

    // Top-aligned with the name's own first line when expanded (not
    // centered across the name+meta block); vertically centered with
    // the name once meta fades away on collapse — matching the approved
    // A + C hybrid ("arrow beside name" at every scroll position, never
    // floating independently above it). Both ends are expressed
    // relative to the same (already-centered) `nameTop`, so the arrow
    // moves down together with the rest of the block instead of
    // trailing behind it. The extra nudge only applies while expanded
    // (tapering to 0 as `t → 1`) so the chip sits a touch lower next to
    // the name at rest, without disturbing its exact centering against
    // the avatar once collapsed.
    final backOffset =
        lerpDouble(-3, nameLineHeight / 2 - _backChipSize / 2, t)! +
        4 * (1 - t);
    final backTop = nameTop + backOffset + 4;
    // Centered against the whole identity block (not just the first
    // line) at every scroll position — recomputed straight from
    // `identityHeight`, so it tracks the header's own smooth collapse
    // instead of a separate hand-tuned lerp, and never jumps.
    final avatarTop = (identityHeight - _avatarSize) / 2;
    final initial = child.name.isNotEmpty ? child.name[0].toUpperCase() : '?';

    return Stack(
      children: [
        // One plain clinical meta line — age, severity, and up to 2
        // diagnoses, dot-separated, with a "+N" tail for the rest (the
        // approved C-direction handling). No pills, no chips. Fades out
        // on collapse, no collapsed equivalent.
        Positioned(
          left: nameLeft,
          right: nameRight,
          top: metaTop,
          child: IgnorePointer(
            ignoring: t > 0,
            child: Opacity(
              opacity: expandedOpacity,
              child: Text(
                _mobileMetaLine(child, severityLabel),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .82),
                  fontWeight: FontWeight.w500,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ),

        // The single morphing name — beside the back button at every
        // scroll position, no second copy anywhere else.
        Positioned(
          left: nameLeft,
          right: nameRight,
          top: nameTop,
          child: Text(
            toTitleCase(child.name),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: nameFontSize,
            ),
          ),
        ),

        // Back navigation — wrapped in a translucent rounded-square chip
        // instead of a bare floating icon, so it reads as grouped with
        // the name rather than detached. Still the exact same
        // `BackButton` (Navigator pop behavior, tooltip, auto-hides
        // when it can't pop) — only its visual footprint is now boxed
        // to the approved ~28px chip.
        Positioned(
          left: r.horizontalPadding,
          top: backTop,
          child: Container(
            width: _backChipSize,
            height: _backChipSize,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(_backChipRadius),
              color: Colors.white.withValues(alpha: .18),
            ),
            child: IconTheme.merge(
              data: const IconThemeData(size: 20),
              child: BackButton(
                color: Colors.white,
                style: IconButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(_backChipSize, _backChipSize),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ),
          ),
        ),

        // Circular avatar — the child's first initial, trailing end of
        // the identity row, same 28px visual weight as the back-button
        // chip. Visible at every scroll position, mobile only.
        Positioned(
          right: r.horizontalPadding,
          top: avatarTop,
          child: CircleAvatar(
            radius: _avatarSize / 2,
            backgroundColor: Colors.white.withValues(alpha: .22),
            child: Text(
              initial,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ),
        ),

        // Tab dock — same gradient surface as everything above it, fixed
        // height, slides up to stay directly under the identity content
        // as it shrinks. Underline indicator (matches the reference's
        // `border-bottom`-active-tab style), never fades — tabs stay
        // reachable at every scroll position.
        //
        // Equal-width (`isScrollable: false`) so all 4 tabs always fit
        // within the screen with no horizontal overflow — safe now that
        // the 4 labels (`_mobileTabs` in `admin_child_report_screen.dart`)
        // are short enough to divide evenly at 390px, "History & Alerts"
        // having been shortened to "History" specifically for this.
        Positioned(
          left: 0,
          right: 0,
          top: identityHeight,
          height: _tabRowHeight,
          child: TabBar(
            tabs: tabs,
            isScrollable: false,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            dividerColor: Colors.transparent,
            labelStyle: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
            unselectedLabelStyle: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  /// Unchanged from the previous mobile/tablet-shared hero — now scoped
  /// to tablet (and any width `Responsive.isMobile` doesn't cover in this
  /// `_buildCompactLayout`), since every concept reviewed for this task
  /// was mobile-only. Tablet's tab bar stays a separate sliver
  /// (`_PinnedTabBarDelegate` in `admin_child_report_screen.dart`).
  Widget _buildTabletHero(double t) {
    final (severityLabel, severityColor) = _severity;
    final expandedOpacity = (1 - t * 2).clamp(0.0, 1.0);
    final collapsedOpacity = ((t - 0.5) * 2).clamp(0.0, 1.0);
    final backButtonTop = r.h(8, tablet: 10);

    return Stack(
      children: [
        Positioned(
          left: r.horizontalPadding,
          right: r.horizontalPadding,
          top: r.h(48, tablet: 52),
          child: IgnorePointer(
            ignoring: t > 0,
            child: Opacity(
              opacity: expandedOpacity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    toTitleCase(child.name),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: r.sp(20, tablet: 22),
                    ),
                  ),
                  r.gapH(8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.cake_outlined,
                            size: r.icon(14),
                            color: Colors.white70,
                          ),
                          r.gapW(4),
                          Text(
                            '${child.ageYears} years',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: r.sp(12.5),
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: r.w(10),
                          vertical: r.h(4),
                        ),
                        decoration: BoxDecoration(
                          color: severityColor.withValues(alpha: .3),
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Text(
                          severityLabel,
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: r.sp(11.5),
                          ),
                        ),
                      ),
                      ...child.diagnosis
                          .take(2)
                          .map(
                            (d) => Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: r.w(10),
                                vertical: r.h(4),
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: .2),
                                borderRadius: BorderRadius.circular(30),
                              ),
                              child: Text(
                                d,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: r.sp(11.5),
                                ),
                              ),
                            ),
                          ),
                      if (child.diagnosis.length > 2)
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: r.w(10),
                            vertical: r.h(4),
                          ),
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.white70),
                            borderRadius: BorderRadius.circular(30),
                          ),
                          child: Text(
                            '+${child.diagnosis.length - 2} more',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: r.sp(11.5),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),

        Positioned(
          right: r.horizontalPadding,
          top: backButtonTop,
          child: IgnorePointer(
            ignoring: t > 0,
            child: Opacity(
              opacity: expandedOpacity,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: r.w(12, tablet: 14),
                  vertical: r.h(6, tablet: 8),
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: r.borderRadius(20, tablet: 22),
                ),
                child: Text(
                  'Admin View',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: r.sp(11.5, tablet: 12.5),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),

        Positioned(
          left: r.horizontalPadding + r.icon(22) + 12,
          right: r.horizontalPadding,
          top: 0,
          height: minExtent,
          child: IgnorePointer(
            ignoring: t < 1,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Opacity(
                opacity: collapsedOpacity,
                child: Text(
                  toTitleCase(child.name),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: r.sp(16),
                  ),
                ),
              ),
            ),
          ),
        ),

        Positioned(
          left: r.horizontalPadding - 12,
          top: backButtonTop - 8,
          child: IconTheme.merge(
            data: IconThemeData(size: r.icon(22)),
            child: const BackButton(color: Colors.white),
          ),
        ),
      ],
    );
  }

  @override
  bool shouldRebuild(covariant _ChildHeroDelegate oldDelegate) =>
      oldDelegate.child != child ||
      oldDelegate.r != r ||
      oldDelegate.tabs != tabs;
}
