import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/string_utils.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/state_widgets.dart' as sw;
import '../screens/therapist_child_profile_screen.dart';

/// `mild` / `moderate` / `severe` -> (background, foreground, label).
/// Matches `center_head/widgets/severity_badge.dart`'s existing mapping
/// (mint/amber/coral) — the one purpose-built severity component already
/// in the app — using the same tint-background/solid-text idiom already
/// established for Session's state badges. Unchanged by this turn (per
/// the approved `NaiviSense B4 Therapist` design's own note: its section
/// 16 mockup uses a different illustrative palette, but the app's real
/// severity→color mapping is existing behavior, not something the visual
/// redesign should change) — only the chip's own shape below changes to
/// match 16c (a rounded-rect badge, not a full pill).
({Color bg, Color fg, String label}) _severityMeta(String severity) {
  final Color color = switch (severity) {
    'moderate' => AppColors.warmYellow,
    'severe' => AppColors.softCoral,
    _ => AppColors.mintGreen, // 'mild' and any unrecognized value
  };
  final String label = switch (severity) {
    'moderate' => 'Moderate',
    'severe' => 'Severe',
    _ => 'Mild',
  };
  return (bg: color.withValues(alpha: .14), fg: color, label: label);
}

/// The unified "Children & Upcoming Sessions" dashboard section, redesigned
/// per the approved `NaiviSense B4 Therapist` Claude Design file, section
/// 16: 16a (mobile), 16b (tablet, 2-column), 16c (desktop, chosen from the
/// three explored desktop options — premium cards with a severity accent
/// bar and a real session sub-panel). Each card still merges a child's
/// profile info with their next actual booked session (derived from the
/// already-loaded [sessions] list — no new fetch); this turn only changes
/// presentation, not data or navigation.
class ChildrenListSection extends StatelessWidget {
  final AsyncValue<List<ChildModel>> children;

  /// Already-loaded on Home (`therapistSessionsProvider`) and threaded
  /// through here — not a new fetch. Used to derive each card's own "next
  /// session" line, the same already-loaded-list-derivation idiom
  /// `TherapistHomeHeader`/`TherapistStatsSection` already use.
  final AsyncValue<List<SessionModel>> sessions;

  const ChildrenListSection({
    super.key,
    required this.children,
    required this.sessions,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Children & Upcoming Sessions',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontSize: r.sp(24, tablet: 28, desktop: 30),
            fontWeight: FontWeight.bold,
          ),
        ),

        r.gapH(16),

        children.when(
          skipLoadingOnReload: true,
          loading: () => const sw.ChildGridSkeleton(count: 3),
          error: (e, _) => sw.AppErrorState.fromException(
            e,
            onRetry: () => ref.invalidate(therapistChildrenProvider),
          ),
          data: (list) {
            if (list.isEmpty) {
              return sw.AppEmptyState.noChildren(
                onAction: () => ref.invalidate(therapistChildrenProvider),
                actionLabel: 'Refresh Roster',
              );
            }

            final crossAxisCount = r.isMobile
                ? 1
                : r.isTablet
                ? 2
                : 3;

            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: list.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                crossAxisSpacing: r.w(16),
                mainAxisSpacing: r.h(16),
                // 16c's desktop card (severity accent bar, a real session
                // sub-panel, a larger avatar) runs taller than 16a/16b's
                // lighter divider-only treatment, so desktop gets its own
                // shorter ratio rather than reusing tablet's.
                childAspectRatio: r.isMobile
                    ? 1.15
                    : r.isTablet
                    ? 1.25
                    : 1.05,
              ),
              itemBuilder: (_, i) =>
                  TherapistChildCard(child: list[i], sessions: sessions),
            );
          },
        ),
      ],
    );
  }
}

void _openProfile(BuildContext context, ChildModel child) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => TherapistChildProfileScreen(child: child)),
  );
}

/// The card itself. Structure follows the approved design exactly per
/// breakpoint:
/// - 16a/16b (mobile/tablet): avatar+name/age+severity header, diagnosis
///   chips, a plain divider-separated "Upcoming session" text block, an
///   outlined "View Profile" button.
/// - 16c (desktop): the same header/chips, plus a severity-colored left
///   accent bar (reusing 11a/725's own accent-bar idiom from the same
///   design file) and a filled session sub-panel, with a solid primary
///   "View Profile" button instead of outlined.
class TherapistChildCard extends StatelessWidget {
  final ChildModel child;
  final AsyncValue<List<SessionModel>> sessions;

  const TherapistChildCard({
    super.key,
    required this.child,
    required this.sessions,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final severity = _severityMeta(child.severity);

    final now = DateTime.now();
    final upcoming =
        sessions.valueOrNull
            ?.where(
              (s) =>
                  s.childId == child.id &&
                  s.status == 'scheduled' &&
                  s.scheduledAt.isAfter(now),
            )
            .toList()
          ?..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    final next = (upcoming?.isNotEmpty ?? false) ? upcoming!.first : null;

    final cardContent = SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: r.avatar(22, tablet: 24, desktop: 29),
                backgroundColor: AppColors.primaryBlue.withValues(alpha: .15),
                child: Text(
                  child.name.isEmpty ? '?' : child.name[0].toUpperCase(),
                  style: TextStyle(
                    color: AppColors.primaryBlue,
                    fontWeight: FontWeight.bold,
                    fontSize: r.sp(15, tablet: 17, desktop: 20),
                  ),
                ),
              ),

              r.gapW(11, tablet: 12, desktop: 13),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      toTitleCase(child.name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: r.sp(15, tablet: 15.5, desktop: 17),
                        fontWeight: r.isDesktop
                            ? FontWeight.w700
                            : FontWeight.w600,
                      ),
                    ),

                    r.gapH(2),

                    Text(
                      '${child.ageYears} yrs',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: r.sp(12, tablet: 12, desktop: 12.5),
                      ),
                    ),
                  ],
                ),
              ),

              // Flexible: on a narrow mobile card, the avatar + this chip
              // (both fixed-size) could together be wider than the whole
              // row even with the name/age Expanded shrunk to nothing —
              // same overflow source ParentChildCard already guards.
              Flexible(child: _SeverityChip(meta: severity, r: r)),
            ],
          ),

          r.gapH(11, tablet: 12, desktop: 14),

          _DiagnosisChips(diagnosis: child.diagnosis, r: r),

          r.gapH(12, tablet: 13, desktop: 14),

          _UpcomingSessionBlock(session: next, r: r),

          r.gapH(12, tablet: 13, desktop: 14),

          _ViewProfileButton(child: child, r: r),
        ],
      ),
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        key: ValueKey('therapist_child_card_${child.id}'),
        onTap: () => _openProfile(context, child),
        // A plain bordered Container instead of the shared `AppCard`
        // (a zero-elevation Material `Card` per the app's own
        // `CardThemeData` — flat by design) — matches the established
        // `ProfileCard`/`SessionCard` idiom already used throughout this
        // same Therapist feature (surface fill + `AppColors.divider`
        // border) so the card actually reads as a defined dashboard tile
        // against the near-white `AppColors.background`, not a borderless
        // white rectangle. `AppCard` itself is untouched — still used
        // as-is by `ParentChildCard` and others.
        child: Container(
          width: double.infinity,
          padding: r.allPadding(13, tablet: 16, desktop: 20),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: r.borderRadius(14, tablet: 16, desktop: 18),
            border: Border.all(color: AppColors.divider),
          ),
          child: r.isDesktop
              // 16c's own severity accent bar (reusing 11a/725's left-bar
              // idiom from the same design file — same shape, coded to
              // this card's severity instead of a session state) sits
              // beside the card's content, both inside the card's own
              // padding, matching the design's `display:flex;gap:14px`.
              ? IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        width: 4,
                        decoration: BoxDecoration(
                          color: severity.fg,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      r.gapW(14),
                      Expanded(child: cardContent),
                    ],
                  ),
                )
              : cardContent,
        ),
      ),
    );
  }
}

class _ViewProfileButton extends StatelessWidget {
  final ChildModel child;
  final Responsive r;

  const _ViewProfileButton({required this.child, required this.r});

  @override
  Widget build(BuildContext context) {
    final minSize = Size(double.infinity, r.h(40, tablet: 40, desktop: 44));
    final shape = RoundedRectangleBorder(
      borderRadius: r.borderRadius(11, tablet: 11, desktop: 12),
    );
    const label = Text(
      'View Profile',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

    // 16c's desktop card uses a solid primary button; 16a/16b (mobile/
    // tablet) keep the outlined secondary style already established
    // elsewhere in this feature (ProfileCard/SessionCard's own action
    // buttons).
    if (r.isDesktop) {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: () => _openProfile(context, child),
          style: ElevatedButton.styleFrom(minimumSize: minSize, shape: shape),
          child: label,
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: () => _openProfile(context, child),
        style: OutlinedButton.styleFrom(minimumSize: minSize, shape: shape),
        child: label,
      ),
    );
  }
}

class _SeverityChip extends StatelessWidget {
  final ({Color bg, Color fg, String label}) meta;
  final Responsive r;

  const _SeverityChip({required this.meta, required this.r});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: r.w(9, tablet: 10, desktop: 10),
        vertical: r.h(4, tablet: 5, desktop: 5),
      ),
      decoration: BoxDecoration(
        color: meta.bg,
        // Rounded-rect, not a full pill — matches 16c's own severity/
        // status badge shape (radius 8) rather than the diagnosis chip's
        // pill shape.
        borderRadius: r.borderRadius(8),
      ),
      child: Text(
        meta.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: meta.fg,
          fontWeight: FontWeight.w600,
          fontSize: r.sp(11),
        ),
      ),
    );
  }
}

/// One pill chip per diagnosis entry, wrapping onto multiple lines —
/// always shows every diagnosis in full (the card's own
/// `SingleChildScrollView` makes an uncapped list always safe now, so the
/// old grid-only `maxItems` cap is gone). Each chip's text is bounded to a
/// generous max width so a single unusually long diagnosis string can't
/// push the row wider than the card — `Wrap` alone doesn't shrink an
/// individual child that's already wider than the available space.
class _DiagnosisChips extends StatelessWidget {
  final List<String> diagnosis;
  final Responsive r;

  const _DiagnosisChips({required this.diagnosis, required this.r});

  @override
  Widget build(BuildContext context) {
    if (diagnosis.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: r.w(8),
      runSpacing: r.h(6, tablet: 8, desktop: 8),
      children: diagnosis.map((d) {
        return Container(
          padding: EdgeInsets.symmetric(horizontal: r.w(12), vertical: r.h(6)),
          decoration: BoxDecoration(
            color: AppColors.primaryBlue.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(30),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: r.w(220, tablet: 260, desktop: 280),
            ),
            child: Text(
              d,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.primaryBlue,
                fontWeight: FontWeight.w600,
                fontSize: r.sp(12),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

/// 'scheduled' / 'completed' / 'cancelled' -> (background, foreground,
/// label). Reuses `SessionCard`'s own `_StateVisuals` badge colors
/// exactly (scheduled: neutral gray, completed: mint, cancelled: coral)
/// instead of a single fixed tint, so the badge's color actually tracks
/// its label. In practice the "next upcoming session" this card derives
/// is always filtered to `status == 'scheduled'` (see [TherapistChildCard]
/// above), so only the neutral variant renders today — the other two stay
/// correct for whenever that ever isn't true, without adding new
/// time-based state derivation the way `SessionCard`'s "Now"/"Notes owed"
/// states do (that logic already lives on the Home dashboard's Today's
/// Sessions cards; duplicating it here was out of scope for this pass).
({Color bg, Color fg, String label}) _statusMeta(String status) {
  return switch (status) {
    'completed' => (
      bg: AppColors.mintGreen.withValues(alpha: .12),
      fg: AppColors.mintGreen,
      label: 'Completed',
    ),
    'cancelled' => (
      bg: AppColors.softCoral.withValues(alpha: .12),
      fg: AppColors.softCoral,
      label: 'Cancelled',
    ),
    _ => (
      bg: AppColors.textSecondary.withValues(alpha: .10),
      fg: AppColors.textSecondary,
      label: 'Scheduled',
    ),
  };
}

/// 'online' / 'offline' -> display label. Kept as "In-Person"/"Online" —
/// matching `SessionModeSelector`'s existing labels already shipped
/// elsewhere in this app (Add/Edit Session) — rather than the design
/// mockup's "Offline" wording, so mode reads the same way everywhere a
/// therapist sees it.
String _modeLabel(String mode) => mode == 'online' ? 'Online' : 'In-Person';

/// The "Upcoming Session" detail block. Per the approved design, mobile/
/// tablet (16a/16b) use a plain divider — no filled background — while
/// desktop (16c) gets a real filled sub-panel; both share the same 3-part
/// content: an uppercase label + status badge row, a bold "date · time"
/// line, and a "type · mode · duration" line. Falls back to
/// [_EmptySessionRow] when there is none.
class _UpcomingSessionBlock extends StatelessWidget {
  final SessionModel? session;
  final Responsive r;

  const _UpcomingSessionBlock({required this.session, required this.r});

  @override
  Widget build(BuildContext context) {
    final next = session;

    if (next == null) {
      return r.isDesktop
          ? _SessionPanel(r: r, child: _emptyContent(r))
          : _SessionDivider(r: r, child: _emptyContent(r));
    }

    final statusMeta = _statusMeta(next.status);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                'UPCOMING SESSION',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: r.sp(10.5, tablet: 10.5, desktop: 10.5),
                  letterSpacing: 0.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            r.gapW(6),
            _StatusPill(meta: statusMeta, r: r),
          ],
        ),

        r.gapH(6, tablet: 6, desktop: 7),

        Text(
          '${AppDateUtils.formatShortDate(next.scheduledAt)} · ${AppDateUtils.formatTime(next.scheduledAt)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: r.sp(13, tablet: 13.5, desktop: 15),
            color: AppColors.textPrimary,
          ),
        ),

        r.gapH(2, tablet: 3, desktop: 3),

        Text(
          '${next.typeLabel} · ${_modeLabel(next.mode)} · ${next.durationMin} min',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: r.sp(12, tablet: 12, desktop: 12.5),
            fontWeight: FontWeight.w500,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );

    return r.isDesktop
        ? _SessionPanel(r: r, child: content)
        : _SessionDivider(r: r, child: content);
  }

  Widget _emptyContent(Responsive r) {
    return Row(
      children: [
        Icon(
          Icons.event_busy_outlined,
          color: AppColors.textSecondary,
          size: r.icon(14, tablet: 15, desktop: 16),
        ),
        r.gapW(8),
        Expanded(
          child: Text(
            'No upcoming session',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: r.sp(12, tablet: 12.5, desktop: 13),
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

/// Mobile/tablet (16a/16b) treatment: a top divider, no filled
/// background — the lighter of the two, matching the design exactly.
class _SessionDivider extends StatelessWidget {
  final Responsive r;
  final Widget child;

  const _SessionDivider({required this.r, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.only(top: r.h(11, tablet: 12, desktop: 12)),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: child,
    );
  }
}

/// Desktop (16c) treatment: a real filled sub-panel (`AppColors.card` —
/// the app's existing neutral "meta panel" tint, already used for
/// score-chart tiles elsewhere, not a new color) instead of a bare
/// divider.
class _SessionPanel extends StatelessWidget {
  final Responsive r;
  final Widget child;

  const _SessionPanel({required this.r, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: r.w(14, tablet: 14, desktop: 14),
        vertical: r.h(13, tablet: 13, desktop: 13),
      ),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: r.borderRadius(13, tablet: 13, desktop: 13),
      ),
      child: child,
    );
  }
}

class _StatusPill extends StatelessWidget {
  final ({Color bg, Color fg, String label}) meta;
  final Responsive r;

  const _StatusPill({required this.meta, required this.r});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: r.w(8, tablet: 9, desktop: 9),
        vertical: r.h(3, tablet: 4, desktop: 4),
      ),
      decoration: BoxDecoration(
        color: meta.bg,
        // Rounded-rect (radius 8), matching the severity badge's shape —
        // not a pill, per 16c.
        borderRadius: r.borderRadius(8),
      ),
      child: Text(
        meta.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: meta.fg,
          fontWeight: FontWeight.w600,
          fontSize: r.sp(10.5),
        ),
      ),
    );
  }
}
