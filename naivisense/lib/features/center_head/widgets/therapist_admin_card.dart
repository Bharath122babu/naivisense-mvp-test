import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/core/utils/string_utils.dart';
import 'package:naivisense/data/models/therapist_overview.dart';

/// Design direction chosen from the "Therapist Card Concepts" canvas
/// (Claude Design) — Option A: the Centre Head purple identity tint
/// (`AppColors.centerHeadGradient`) on a floating-header card, plus a
/// 3-cell quick-scan stat row (Children / Experience / Specialties)
/// replacing the old header-corner "years" pill. Every field the
/// previous version showed is still shown — qualification and each
/// child's diagnosis were dropped from the reviewed mockup only because
/// it used two-child sample data in a small canvas frame; nothing in
/// the approved direction actually asked to drop them, so both are kept
/// here (per-project rule: don't remove existing functionality/content
/// to make a UI change easier). The years pill is the one thing that's
/// genuinely gone — it's now the "Experience" stat cell instead of
/// living in two places at once. Same expand/collapse interaction for
/// the children list as before (no detail screen exists to navigate
/// to).
class TherapistAdminCard extends StatefulWidget {
  final TherapistOverview therapist;

  /// Mobile only: this card is always alone in its own row there (1
  /// real column via `TherapistsSection`'s `MasonryGridView`), so the
  /// placeholder rows below — which exist purely to keep this card the
  /// same height as its *neighbors* in a 2-3 column grid — have nothing
  /// to align with and are pure wasted space. `compact: true` skips
  /// them; every real field/badge still renders exactly as before.
  final bool compact;

  const TherapistAdminCard({
    super.key,
    required this.therapist,
    this.compact = false,
  });

  @override
  State<TherapistAdminCard> createState() => _TherapistAdminCardState();
}

class _TherapistAdminCardState extends State<TherapistAdminCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final therapist = widget.therapist;
    const accent = AppColors.mintGreen;
    final identity = AppColors.centerHeadGradient.colors.first;

    final visibleChildren = _expanded
        ? therapist.children
        : therapist.children.take(2).toList();

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(14, tablet: 16, desktop: 16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Identity header — subtle Centre Head purple tint, avatar as a
          // white ring on top of it (Option A's floating-header look).
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              r.w(13, tablet: 16, desktop: 18),
              r.h(13, tablet: 16, desktop: 18),
              r.w(13, tablet: 16, desktop: 18),
              r.h(10, tablet: 12, desktop: 13),
            ),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  identity.withValues(alpha: .10),
                  identity.withValues(alpha: .02),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: r.avatar(22, tablet: 24, desktop: 27) * 2,
                  height: r.avatar(22, tablet: 24, desktop: 27) * 2,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.surface,
                    border: Border.all(
                      color: identity.withValues(alpha: .35),
                      width: 2,
                    ),
                  ),
                  child: Text(
                    therapist.name.isNotEmpty
                        ? therapist.name[0].toUpperCase()
                        : '?',
                    style: TextStyle(
                      color: identity,
                      fontWeight: FontWeight.bold,
                      fontSize: r.sp(15, tablet: 18, desktop: 20),
                    ),
                  ),
                ),

                r.gapW(11, tablet: 12, desktop: 12),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        toTitleCase(therapist.name),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: r.sp(15, tablet: 16, desktop: 17),
                        ),
                      ),
                      r.gapH(2),
                      Text(
                        therapist.phone,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: r.sp(12, tablet: 12.5, desktop: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: EdgeInsets.fromLTRB(
              r.w(13, tablet: 16, desktop: 18),
              r.h(11, tablet: 12, desktop: 13),
              r.w(13, tablet: 16, desktop: 18),
              r.h(13, tablet: 16, desktop: 18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final qualification = Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.school_outlined,
                          size: r.icon(14, tablet: 15, desktop: 15),
                          color: accent,
                        ),
                        r.gapW(6),
                        Expanded(
                          child: Text(
                            therapist.qualification.isEmpty
                                ? 'Qualification not available'
                                : therapist.qualification,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: r.sp(12, tablet: 12.5, desktop: 13),
                            ),
                          ),
                        ),
                      ],
                    );
                    final rating = _SessionRating(therapist: therapist);
                    if (constraints.maxWidth < 380 ||
                        MediaQuery.textScalerOf(context).scale(12) > 16) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          qualification,
                          r.gapH(8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: rating,
                          ),
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: qualification),
                        r.gapW(12),
                        rating,
                      ],
                    );
                  },
                ),

                // Always reserves a chip-row's height, even with zero
                // specialties on file — a therapist missing this field
                // in the database otherwise renders a visibly shorter
                // card than one with it filled in, in the same
                // masonry-grid row. Shows nothing when empty, same
                // `Visibility(maintainSize: true)` idiom already used
                // for the children panel below. Skipped in `compact`
                // mode (mobile): a card that's always alone in its own
                // row has no neighbor to align height with, so the
                // reserved space would just be dead space.
                r.gapH(widget.compact ? 6 : 9, tablet: 10, desktop: 10),
                therapist.specialties.isEmpty
                    ? (widget.compact
                          ? const SizedBox.shrink()
                          : Visibility(
                              key: const Key('specialties-visibility'),
                              visible: false,
                              maintainSize: true,
                              maintainAnimation: true,
                              maintainState: true,
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: r.w(10),
                                  vertical: r.h(5),
                                ),
                                child: Text(
                                  '—',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: r.sp(11),
                                  ),
                                ),
                              ),
                            ))
                    : Wrap(
                        spacing: r.w(6),
                        runSpacing: r.h(6),
                        children: therapist.specialties.map((s) {
                          return Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: r.w(10),
                              vertical: r.h(5),
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: .08),
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: r.w(180, tablet: 200, desktop: 220),
                              ),
                              child: Text(
                                s,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: accent,
                                  fontWeight: FontWeight.w600,
                                  fontSize: r.sp(11),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),

                r.gapH(widget.compact ? 8 : 11, tablet: 12, desktop: 13),

                Row(
                  children: [
                    Expanded(
                      child: _StatCell(
                        value: '${therapist.children.length}',
                        label: 'Children',
                        color: AppColors.primaryBlue,
                        r: r,
                      ),
                    ),
                    r.gapW(8),
                    Expanded(
                      child: _StatCell(
                        value: '${therapist.yearsExperience} yrs',
                        label: 'Experience',
                        color: accent,
                        r: r,
                      ),
                    ),
                    r.gapW(8),
                    Expanded(
                      child: _StatCell(
                        value: '${therapist.specialties.length}',
                        label: 'Specialties',
                        color: identity,
                        r: r,
                      ),
                    ),
                  ],
                ),

                r.gapH(widget.compact ? 8 : 11, tablet: 12, desktop: 13),

                Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(
                    horizontal: r.w(11, tablet: 12, desktop: 12),
                    vertical: r.h(9, tablet: 10, desktop: 10),
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: r.borderRadius(11, tablet: 12, desktop: 12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Assigned Children',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: r.sp(11.5, tablet: 12, desktop: 12),
                        ),
                      ),

                      r.gapH(8),

                      // Reuses the same 2-line row template as a real
                      // child (not just a single short line) so this
                      // takes up exactly one row's worth of height —
                      // otherwise "No assigned children" alone would be
                      // shorter than a real row, undermining the
                      // 2-row-height padding below. The blank second
                      // line only exists for that row-height match, so
                      // it's skipped in `compact` mode along with the
                      // placeholder rows below it.
                      if (therapist.children.isEmpty)
                        Padding(
                          padding: EdgeInsets.only(bottom: r.h(7)),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'No assigned children',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: r.sp(12.5),
                                      ),
                                    ),
                                    if (!widget.compact)
                                      Text(
                                        '',
                                        style: TextStyle(fontSize: r.sp(10.5)),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                      ...visibleChildren.map((child) {
                        final (
                          severityBg,
                          severityFg,
                        ) = switch (child.severity) {
                          'moderate' => (
                            AppColors.warmYellow.withValues(alpha: .16),
                            AppColors.warmYellow,
                          ),
                          'severe' => (
                            AppColors.softCoral.withValues(alpha: .16),
                            AppColors.softCoral,
                          ),
                          _ => (
                            AppColors.mintGreen.withValues(alpha: .16),
                            AppColors.mintGreen,
                          ),
                        };

                        return Padding(
                          padding: EdgeInsets.only(bottom: r.h(7)),
                          child: Row(
                            children: [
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
                                        fontWeight: FontWeight.w600,
                                        fontSize: r.sp(12.5),
                                      ),
                                    ),
                                    if (child.diagnosis.isNotEmpty)
                                      Text(
                                        child.diagnosis.join(', '),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: AppColors.textSecondary,
                                          fontSize: r.sp(10.5),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              r.gapW(6),
                              if (child.severity.isNotEmpty)
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: r.w(6),
                                    vertical: r.h(2),
                                  ),
                                  decoration: BoxDecoration(
                                    color: severityBg,
                                    borderRadius: r.borderRadius(6),
                                  ),
                                  child: Text(
                                    child.severity[0].toUpperCase() +
                                        child.severity.substring(1),
                                    style: TextStyle(
                                      color: severityFg,
                                      fontWeight: FontWeight.w600,
                                      fontSize: r.sp(9.5),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      }),

                      // Pads the collapsed panel out to the same height as
                      // if it always had 2 assigned children — otherwise a
                      // therapist with 0/1 children renders a visibly
                      // shorter card than one with 2+, in the same
                      // masonry-grid row. Only affects the collapsed
                      // default view; expanding to show >2 real children
                      // (unchanged interaction) still grows the card.
                      // Skipped in `compact` mode (mobile): a card that's
                      // always alone in its own row has no neighbor to
                      // align height with, so this would just be dead
                      // space.
                      if (!_expanded && !widget.compact)
                        ...List.generate(
                          (2 -
                                  (therapist.children.isEmpty
                                      ? 1
                                      : visibleChildren.length))
                              .clamp(0, 2),
                          (_) => _PlaceholderChildRow(r: r),
                        ),

                      // The "+N more" link's own height is now part of
                      // the baseline too — a therapist with 2 or fewer
                      // children reserves an invisible placeholder the
                      // same size as that link, so every card in the
                      // grid ends up the same height whether it has
                      // 0, 1, 2, or more than 2 children. Skipped in
                      // `compact` mode for the same reason as above.
                      if (therapist.children.length > 2)
                        InkWell(
                          borderRadius: r.borderRadius(8),
                          onTap: () => setState(() => _expanded = !_expanded),
                          child: Padding(
                            padding: EdgeInsets.only(top: r.h(1)),
                            child: Text(
                              _expanded
                                  ? 'Show less'
                                  : '+${therapist.children.length - 2} more',
                              style: TextStyle(
                                color: AppColors.primaryBlue,
                                fontWeight: FontWeight.w600,
                                fontSize: r.sp(11.5),
                              ),
                            ),
                          ),
                        )
                      else if (!widget.compact)
                        _PlaceholderLinkRow(r: r),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Invisible stand-in for one real child row, reserving the exact same
/// layout space (two text lines + a severity-badge-sized box) without
/// showing anything — `Visibility(visible: false, maintainSize: true)`
/// keeps its size in the layout while painting nothing. Used only to
/// pad the collapsed "Assigned Children" panel out to a consistent
/// 2-row height regardless of how many children a therapist actually
/// has; never shown, so there's no fabricated content on screen.
class _PlaceholderChildRow extends StatelessWidget {
  final Responsive r;

  const _PlaceholderChildRow({required this.r});

  @override
  Widget build(BuildContext context) {
    return Visibility(
      visible: false,
      maintainSize: true,
      maintainAnimation: true,
      maintainState: true,
      child: Padding(
        padding: EdgeInsets.only(bottom: r.h(7)),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '—',
                    maxLines: 1,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: r.sp(12.5),
                    ),
                  ),
                  Text(
                    '—',
                    maxLines: 1,
                    style: TextStyle(fontSize: r.sp(10.5)),
                  ),
                ],
              ),
            ),
            r.gapW(6),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: r.w(6),
                vertical: r.h(2),
              ),
              child: Text(
                '—',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: r.sp(9.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Invisible stand-in for the "+N more" link, reserving its exact
/// layout space without showing anything — used whenever a therapist
/// has 2 or fewer children (so the real link never appears) to keep
/// every card's collapsed height the same as one that does show it.
class _PlaceholderLinkRow extends StatelessWidget {
  final Responsive r;

  const _PlaceholderLinkRow({required this.r});

  @override
  Widget build(BuildContext context) {
    return Visibility(
      visible: false,
      maintainSize: true,
      maintainAnimation: true,
      maintainState: true,
      child: Padding(
        padding: EdgeInsets.only(top: r.h(1)),
        child: Text(
          '+more',
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: r.sp(11.5)),
        ),
      ),
    );
  }
}

/// One cell of the "Children / Experience / Specialties" quick-scan row
/// — the new stat introduced by Option A. All three values are real:
/// `therapist.children.length`, `therapist.yearsExperience`,
/// `therapist.specialties.length`.
class _StatCell extends StatelessWidget {
  final String value;
  final String label;
  final Color color;
  final Responsive r;

  const _StatCell({
    required this.value,
    required this.label,
    required this.color,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: r.w(7, tablet: 8, desktop: 8),
        vertical: r.h(9),
      ),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: r.borderRadius(11, tablet: 11, desktop: 11),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: r.sp(14, tablet: 14.5, desktop: 15),
            ),
          ),
          r.gapH(2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
              fontSize: r.sp(9, tablet: 9.5, desktop: 9.5),
              letterSpacing: .2,
            ),
          ),
        ],
      ),
    );
  }
}

class _SessionRating extends StatelessWidget {
  final TherapistOverview therapist;
  const _SessionRating({required this.therapist});

  @override
  Widget build(BuildContext context) {
    final average = therapist.sessionRatingAverage;
    final count = therapist.sessionRatingCount;
    final rated = average != null && count > 0;
    final reviews = '$count ${count == 1 ? 'review' : 'reviews'}';
    final description = rated
        ? 'Parent session rating: ${average.toStringAsFixed(1)} out of 5, from $reviews'
        : 'No parent session reviews yet';
    return Tooltip(
      message:
          '$description. All submitted parent session reviews; session experience, separate from clinical progress.',
      child: Semantics(
        label: description,
        child: ExcludeSemantics(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  rated ? Icons.star_rounded : Icons.star_outline_rounded,
                  size: 16,
                  color: rated ? AppColors.warning : AppColors.textSecondary,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    rated
                        ? '${average.toStringAsFixed(1)} · $reviews'
                        : 'Not yet rated',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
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
