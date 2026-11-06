import 'package:naivisense/data/services/media_service.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/core/utils/string_utils.dart';
import 'package:naivisense/data/models/child.dart';

/// Design direction chosen from the "Children Card Concepts" canvas
/// (Claude Design) — Concept D: the same Centre Head purple identity
/// tint and floating-header treatment already applied to
/// `TherapistAdminCard`/`ParentAdminCard`, plus a 3-cell quick-scan
/// stat row (Therapists / Diagnosis / Severity). Unlike those two
/// cards, this one keeps a real, explicit action at the bottom — "View
/// Full Report" is genuine, working navigation, not an omitted
/// placeholder — but as a light text-and-chevron row instead of a
/// boxed button, since this card is already the densest of the three
/// (avatar, parent, diagnosis chips, 3 stats, therapists list). Same
/// navigation (`View Report` → `/center-head/child/:id` with the child
/// passed as `extra`, unchanged), same whole-card-tap-to-open behavior.
///
/// Height-consistency pass (matching the same fix already applied to
/// `TherapistAdminCard`/`ParentAdminCard`): a `ChildModel` can carry
/// any number of diagnoses (previously an unbounded `Wrap` — a child
/// with one diagnosis rendered a visibly shorter card than one with
/// four, in the same masonry-grid row) and the assigned-therapists
/// panel had the same "+N more" height gap the other two cards had.
/// Diagnosis is now capped to 2 + an inline "+N more"/"Show less"
/// toggle (this card's own state, hence now `StatefulWidget`) — the
/// same "show 2, then a button" shape already used for the children
/// lists on the other two cards, just as inline chips instead of a
/// full-width list, since that's the shape diagnoses already had here.
/// The therapists panel gets the identical 2-row + reserved-link-height
/// baseline the other two cards already have. The parent-name line is
/// now always reserved space too (`Visibility(maintainSize: true)`,
/// blank when absent) instead of being omitted outright.
class ChildAdminCard extends StatefulWidget {
  final ChildModel child;

  /// Mobile only: `ChildrenSection` renders this card alone in a plain
  /// `Column` there (1 real column, no grid-row neighbor), so the
  /// `_TherapistsBlock`'s placeholder rows below — which exist purely to
  /// keep this card the same height as its *neighbors* in a 2-3 column
  /// grid — have nothing to align with and are pure wasted space.
  /// `compact: true` skips them; every real field/badge still renders
  /// exactly as before.
  final bool compact;

  const ChildAdminCard({super.key, required this.child, this.compact = false});

  @override
  State<ChildAdminCard> createState() => _ChildAdminCardState();
}

class _ChildAdminCardState extends State<ChildAdminCard> {
  bool _diagnosisExpanded = false;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final child = widget.child;
    final identity = AppColors.centerHeadGradient.colors.first;

    final (severityLabel, severityFg) = switch (child.severity) {
      'moderate' => ('Moderate', AppColors.warmYellow),
      'severe' => ('Severe', AppColors.softCoral),
      _ => ('Mild', AppColors.mintGreen),
    };

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => _openReport(context, child),
        child: Container(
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
              // Identity header — subtle Centre Head purple tint,
              // avatar as a white ring on top of it (matches
              // TherapistAdminCard/ParentAdminCard exactly).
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
                    _ChildAvatar(child: child, r: r, identity: identity),

                    r.gapW(11, tablet: 12, desktop: 12),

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
                              fontWeight: FontWeight.w700,
                              fontSize: r.sp(15, tablet: 16, desktop: 17),
                            ),
                          ),
                          r.gapH(2),
                          Text(
                            '${child.ageYears} years',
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
                  r.h(11, tablet: 12, desktop: 13),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Always reserves the parent-name row's height,
                    // even when a child has none on file — otherwise
                    // a child missing this field in the database
                    // renders a visibly shorter card than one with
                    // it filled in, in the same masonry-grid row.
                    Visibility(
                      visible:
                          child.parentName != null &&
                          child.parentName!.isNotEmpty,
                      maintainSize: true,
                      maintainAnimation: true,
                      maintainState: true,
                      child: _InfoLine(
                        icon: Icons.family_restroom,
                        color: identity,
                        text: child.parentName ?? '',
                        r: r,
                      ),
                    ),
                    r.gapH(widget.compact ? 8 : 11, tablet: 12, desktop: 13),

                    _DiagnosisChips(
                      diagnosis: child.diagnosis,
                      expanded: _diagnosisExpanded,
                      onToggle: () => setState(
                        () => _diagnosisExpanded = !_diagnosisExpanded,
                      ),
                      r: r,
                    ),

                    r.gapH(11, tablet: 12, desktop: 13),

                    Row(
                      children: [
                        Expanded(
                          child: _StatCell(
                            value: '${child.therapists.length}',
                            label: 'Therapists',
                            color: AppColors.mintGreen,
                            r: r,
                          ),
                        ),
                        r.gapW(8),
                        Expanded(
                          child: _StatCell(
                            value: '${child.diagnosis.length}',
                            label: 'Diagnosis',
                            color: AppColors.primaryBlue,
                            r: r,
                          ),
                        ),
                        r.gapW(8),
                        Expanded(
                          child: _StatCell(
                            value: severityLabel,
                            label: 'Severity',
                            color: severityFg,
                            r: r,
                          ),
                        ),
                      ],
                    ),

                    r.gapH(widget.compact ? 8 : 11, tablet: 12, desktop: 13),

                    _TherapistsBlock(
                      child: child,
                      r: r,
                      compact: widget.compact,
                    ),
                  ],
                ),
              ),

              Container(height: 1, color: AppColors.divider),

              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _openReport(context, child),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      vertical: r.h(11, tablet: 12, desktop: 12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'View Full Report',
                          style: TextStyle(
                            color: identity,
                            fontWeight: FontWeight.w700,
                            fontSize: r.sp(13, tablet: 13.5, desktop: 14),
                          ),
                        ),
                        r.gapW(5),
                        Icon(
                          Icons.chevron_right,
                          size: r.icon(16),
                          color: identity,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void _openReport(BuildContext context, ChildModel child) {
  context.push('/center-head/child/${child.id}', extra: child);
}

String _therapistDisplayName(String id, String? name) {
  if (name != null && name.isNotEmpty) return name;
  if (id.length <= 8) return id;
  return id.substring(0, 8);
}

/// Falls back to the initial-letter circle when `avatarUrl` is absent
/// (the common case: no upload flow sets it anywhere), otherwise shows
/// the real photo inside the same white-ring treatment
/// `TherapistAdminCard`/`ParentAdminCard` use.
class _ChildAvatar extends StatelessWidget {
  final ChildModel child;
  final Responsive r;
  final Color identity;

  const _ChildAvatar({
    required this.child,
    required this.r,
    required this.identity,
  });

  @override
  Widget build(BuildContext context) {
    final url = child.avatarUrl;
    final hasPhoto = url != null && url.isNotEmpty;
    final diameter = r.avatar(22, tablet: 24, desktop: 27) * 2;

    return Container(
      width: diameter,
      height: diameter,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.surface,
        border: Border.all(color: identity.withValues(alpha: .35), width: 2),
        image: hasPhoto
            ? DecorationImage(
                image: NetworkImage(absoluteMediaUrl(url)),
                fit: BoxFit.cover,
                onError: (_, _) {},
              )
            : null,
      ),
      child: hasPhoto
          ? null
          : Text(
              child.name.isEmpty ? '?' : child.name[0].toUpperCase(),
              style: TextStyle(
                color: identity,
                fontWeight: FontWeight.bold,
                fontSize: r.sp(15, tablet: 18, desktop: 20),
              ),
            ),
    );
  }
}

/// The "Therapists / Diagnosis / Severity" quick-scan row — the same
/// idiom as `TherapistAdminCard`/`ParentAdminCard`'s own `_StatCell`
/// (duplicated per-file, matching this codebase's existing convention
/// for small per-card style helpers). All three values are real:
/// `child.therapists.length`, `child.diagnosis.length`, `child.severity`.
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

class _InfoLine extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  final Responsive r;

  const _InfoLine({
    required this.icon,
    required this.color,
    required this.text,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: color, size: r.icon(14, tablet: 15, desktop: 15)),
        r.gapW(6),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: r.sp(12, tablet: 12.5, desktop: 13),
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

/// Diagnosis chips, capped to 2 + an inline "+N more"/"Show less"
/// toggle (this card's own `_diagnosisExpanded` state) — the same
/// "show 2, then a button" shape the children lists on
/// `TherapistAdminCard`/`ParentAdminCard` already use, in chip form
/// since that's the shape diagnoses already had. A completely empty
/// diagnosis list still reserves one chip's worth of height (an
/// invisible placeholder, matching the `Visibility(maintainSize: true)`
/// idiom already used for the parent-name row and on the other two
/// cards) instead of collapsing to the shorter "Diagnosis not
/// available" text that used to sit here.
class _DiagnosisChips extends StatelessWidget {
  final List<String> diagnosis;
  final bool expanded;
  final VoidCallback onToggle;
  final Responsive r;

  const _DiagnosisChips({
    required this.diagnosis,
    required this.expanded,
    required this.onToggle,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    final visible = expanded ? diagnosis : diagnosis.take(2).toList();

    return Wrap(
      spacing: r.w(6),
      runSpacing: r.h(6),
      children: [
        if (diagnosis.isEmpty)
          Visibility(
            visible: false,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: _chip('—', AppColors.primaryBlue, r),
          )
        else
          ...visible.map((d) => _chip(d, AppColors.primaryBlue, r)),
        if (diagnosis.length > 2)
          GestureDetector(
            onTap: onToggle,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: r.w(10),
                vertical: r.h(5),
              ),
              decoration: BoxDecoration(
                border: Border.all(
                  color: AppColors.primaryBlue.withValues(alpha: .35),
                ),
                borderRadius: BorderRadius.circular(30),
              ),
              child: Text(
                expanded ? 'Show less' : '+${diagnosis.length - 2} more',
                maxLines: 1,
                style: TextStyle(
                  color: AppColors.primaryBlue,
                  fontWeight: FontWeight.w600,
                  fontSize: r.sp(11),
                ),
              ),
            ),
          ),
      ],
    );
  }

  static Widget _chip(String label, Color color, Responsive r) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: r.w(10), vertical: r.h(5)),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(30),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: r.w(180, tablet: 200, desktop: 220),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w600,
            fontSize: r.sp(11),
          ),
        ),
      ),
    );
  }
}

/// Invisible stand-in for one real "Assigned Therapists" row (a single
/// name + therapy-type line, unlike the 2-line name+diagnosis rows on
/// the other two cards' children panels) — reserves the exact same
/// layout space without showing anything.
class _PlaceholderTherapistRow extends StatelessWidget {
  final Responsive r;

  const _PlaceholderTherapistRow({required this.r});

  @override
  Widget build(BuildContext context) {
    return Visibility(
      visible: false,
      maintainSize: true,
      maintainAnimation: true,
      maintainState: true,
      child: Padding(
        padding: EdgeInsets.only(bottom: r.h(4)),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '—',
                maxLines: 1,
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: r.sp(12),
                ),
              ),
            ),
            r.gapW(6),
            Flexible(
              child: Text(
                '—',
                maxLines: 1,
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: r.sp(11)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Invisible stand-in for the "+N more" link, reserving its exact
/// layout space without showing anything — used whenever a child has
/// 2 or fewer assigned therapists (so the real link never appears) to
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

/// Same "up to 2 inline + N more dialog" interaction the card already
/// had. Now also reserves a consistent 2-row + link-height baseline —
/// the same fix already applied to `TherapistAdminCard`/
/// `ParentAdminCard`'s own children panels — so a child with 0, 1, 2,
/// or more than 2 assigned therapists all render the same panel
/// height. The header no longer shows a count badge (that's now the
/// "Therapists" stat cell above).
class _TherapistsBlock extends StatelessWidget {
  final ChildModel child;
  final Responsive r;

  /// See `ChildAdminCard.compact` — skips the placeholder rows below
  /// when this card has no grid-row neighbor to align height with.
  final bool compact;

  const _TherapistsBlock({
    required this.child,
    required this.r,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final visibleTherapists = child.therapists.take(2).toList();
    final occupiedSlots = child.therapists.isEmpty
        ? 1
        : visibleTherapists.length;
    final placeholderCount = (2 - occupiedSlots).clamp(0, 2);

    return Container(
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
            'Assigned Therapists',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: r.sp(11.5, tablet: 12, desktop: 12),
            ),
          ),

          r.gapH(7),

          if (child.therapists.isEmpty)
            Padding(
              padding: EdgeInsets.only(bottom: r.h(4)),
              child: Text(
                'No therapist assigned',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: r.sp(11.5),
                ),
              ),
            ),

          ...visibleTherapists.map((t) {
            final name = _therapistDisplayName(t.therapistId, t.therapistName);
            return Padding(
              padding: EdgeInsets.only(bottom: r.h(4)),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w500,
                        fontSize: r.sp(12),
                      ),
                    ),
                  ),
                  if (t.therapyType.isNotEmpty) ...[
                    r.gapW(6),
                    Flexible(
                      child: Text(
                        t.therapyLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: r.sp(11),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),

          if (!compact)
            ...List.generate(
              placeholderCount,
              (_) => _PlaceholderTherapistRow(r: r),
            ),

          if (child.therapists.length > 2)
            InkWell(
              borderRadius: r.borderRadius(8),
              onTap: () => _showAllTherapists(context, child, r),
              child: Padding(
                padding: EdgeInsets.only(top: r.h(1)),
                child: Text(
                  '+${child.therapists.length - 2} more',
                  style: TextStyle(
                    color: AppColors.primaryBlue,
                    fontWeight: FontWeight.w600,
                    fontSize: r.sp(11.5),
                  ),
                ),
              ),
            )
          else if (!compact)
            _PlaceholderLinkRow(r: r),
        ],
      ),
    );
  }

  void _showAllTherapists(
    BuildContext context,
    ChildModel child,
    Responsive r,
  ) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(
          "${child.name}'s Therapists",
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: r.sp(18)),
        ),
        content: SizedBox(
          width: r.isMobile ? double.maxFinite : 420,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: child.therapists.length,
            separatorBuilder: (_, _) => Divider(height: r.h(16)),
            itemBuilder: (_, index) {
              final t = child.therapists[index];
              final name = _therapistDisplayName(
                t.therapistId,
                t.therapistName,
              );
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: r.avatar(18),
                  backgroundColor: AppColors.mintGreen.withValues(alpha: .12),
                  child: Text(
                    name[0].toUpperCase(),
                    style: TextStyle(
                      color: AppColors.mintGreen,
                      fontWeight: FontWeight.bold,
                      fontSize: r.sp(13),
                    ),
                  ),
                ),
                title: Text(
                  name,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: r.sp(14),
                  ),
                ),
                subtitle: Text(
                  t.therapyLabel,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: r.sp(12),
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
