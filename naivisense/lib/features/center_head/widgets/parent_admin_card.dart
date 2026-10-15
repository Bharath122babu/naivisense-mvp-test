import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/core/utils/string_utils.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/user.dart';

/// Same design direction chosen for `TherapistAdminCard` (Option A from
/// the "Therapist Card Concepts" canvas), carried over to Parent
/// Management for visual consistency across the two: a floating-header
/// card with the Centre Head purple identity tint
/// (`AppColors.centerHeadGradient`) and a 2-cell quick-scan stat row
/// (Children / Status) in place of the old header-corner Active/
/// Inactive pill — the same field, just relocated so it isn't shown
/// twice. Only 2 cells, not 3 like the Therapist card: `UserModel`
/// (parent) has exactly two stat-worthy fields (linked-children count,
/// active status) — a third would have to be invented, so it isn't
/// added. Every other field the previous version showed (email, each
/// child's diagnosis) is unchanged — nothing dropped to make the
/// restyle easier. Same expand/collapse interaction for the children
/// list as before (no parent detail screen exists to navigate to).
class ParentAdminCard extends StatefulWidget {
  final UserModel parent;
  final List<ChildModel> children;

  /// Mobile only: this card is always alone in its own row there (1
  /// real column via `ParentsSection`'s `MasonryGridView`), so the
  /// placeholder rows below — which exist purely to keep this card the
  /// same height as its *neighbors* in a 2-3 column grid — have nothing
  /// to align with and are pure wasted space. `compact: true` skips
  /// them; every real field/badge still renders exactly as before.
  final bool compact;

  const ParentAdminCard({
    super.key,
    required this.parent,
    required this.children,
    this.compact = false,
  });

  @override
  State<ParentAdminCard> createState() => _ParentAdminCardState();
}

class _ParentAdminCardState extends State<ParentAdminCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final parent = widget.parent;
    const accent = AppColors.mintGreen;
    final identity = AppColors.centerHeadGradient.colors.first;
    final statusColor = parent.isActive ? AppColors.success : AppColors.error;

    final visibleChildren = _expanded
        ? widget.children
        : widget.children.take(2).toList();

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
          // white ring on top of it (matches TherapistAdminCard exactly).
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
                    parent.name.isNotEmpty ? parent.name[0].toUpperCase() : '?',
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
                        toTitleCase(parent.name),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: r.sp(15, tablet: 16, desktop: 17),
                        ),
                      ),
                      r.gapH(2),
                      Text(
                        parent.phone,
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
                // Always reserves the email row's height, even when a
                // parent has no email on file — otherwise a parent
                // missing this field in the database renders a visibly
                // shorter card than one with it filled in, in the same
                // masonry-grid row. `Visibility(maintainSize: true)` —
                // same idiom already used for the children panel below.
                // Skipped entirely in `compact` mode when there's no
                // email to show: a card that's always alone in its own
                // row has no neighbor to align height with, so the
                // reserved space would just be dead space.
                if (widget.compact &&
                    (parent.email == null || parent.email!.isEmpty))
                  const SizedBox.shrink()
                else
                  Visibility(
                    key: const Key('email-visibility'),
                    visible: parent.email != null && parent.email!.isNotEmpty,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: Row(
                      children: [
                        Icon(
                          Icons.mail_outline,
                          size: r.icon(14, tablet: 15, desktop: 15),
                          color: accent,
                        ),
                        r.gapW(6),
                        Expanded(
                          child: Text(
                            parent.email ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: r.sp(12, tablet: 12.5, desktop: 13),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                r.gapH(widget.compact ? 8 : 11, tablet: 12, desktop: 13),

                Row(
                  children: [
                    Expanded(
                      child: _StatCell(
                        value: '${widget.children.length}',
                        label: 'Children',
                        color: AppColors.primaryBlue,
                        r: r,
                      ),
                    ),
                    r.gapW(8),
                    Expanded(
                      child: _StatCell(
                        value: parent.isActive ? 'Active' : 'Inactive',
                        label: 'Status',
                        color: statusColor,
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
                        'Children',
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
                      // otherwise "No children enrolled" alone would be
                      // shorter than a real row, undermining the
                      // 2-row-height padding below. The blank second
                      // line only exists for that row-height match, so
                      // it's skipped in `compact` mode along with the
                      // placeholder rows below it.
                      if (widget.children.isEmpty)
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
                                      'No children enrolled',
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
                      // if this parent always had 2 linked children —
                      // otherwise a parent with 0/1 children renders a
                      // visibly shorter card than one with 2+, in the
                      // same masonry-grid row. Only affects the collapsed
                      // default view; expanding to show >2 real children
                      // (unchanged interaction) still grows the card.
                      if (!_expanded && !widget.compact)
                        ...List.generate(
                          (2 -
                                  (widget.children.isEmpty
                                      ? 1
                                      : visibleChildren.length))
                              .clamp(0, 2),
                          (_) => _PlaceholderChildRow(r: r),
                        ),

                      // The "+N more" link's own height is now part of
                      // the baseline too — a parent with 2 or fewer
                      // children reserves an invisible placeholder the
                      // same size as that link, so every card in the
                      // grid ends up the same height whether it has
                      // 0, 1, 2, or more than 2 children.
                      if (widget.children.length > 2)
                        InkWell(
                          borderRadius: r.borderRadius(8),
                          onTap: () => setState(() => _expanded = !_expanded),
                          child: Padding(
                            padding: EdgeInsets.only(top: r.h(1)),
                            child: Text(
                              _expanded
                                  ? 'Show less'
                                  : '+${widget.children.length - 2} more',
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
/// pad the collapsed "Children" panel out to a consistent 2-row height
/// regardless of how many children a parent actually has linked; never
/// shown, so there's no fabricated content on screen.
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
/// layout space without showing anything — used whenever a parent has
/// 2 or fewer linked children (so the real link never appears) to
/// keep every card's collapsed height the same as one that does show
/// it.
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

/// The "Children / Status" quick-scan row — the same idiom as
/// `TherapistAdminCard`'s `_StatCell` (duplicated per-file rather than
/// shared, matching this codebase's existing convention for small
/// per-card style helpers like `_StatusBadge`). Both values are real:
/// `widget.children.length` and `parent.isActive`.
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
