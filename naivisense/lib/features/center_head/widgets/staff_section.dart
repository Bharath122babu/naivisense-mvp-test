import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/utils/string_utils.dart';

/// Session Snapshot redesign: assigned therapists and the parent — the
/// same data as before (`child.therapists`, `child.parentName`/
/// `parentPhone`), no new fetch — merged into **one** bordered list
/// instead of two separate panels (a tinted "Assigned Therapists" block
/// plus a distinct parent card). The "first 2 + N more" expand/collapse
/// behavior for a longer therapist list is unchanged.
///
/// Each row also now expands **in place** on tap (approved design:
/// "Care Team Accordion") — no navigation, no new screen. The row's
/// trailing text (a therapist's therapy type, or the parent's phone)
/// swaps for a "−" while open, which — like tapping the row again —
/// collapses it back. The detail panel only ever shows fields the real
/// model already has (a therapist's `schedule`/`therapistPhone`, or the
/// parent's phone); nothing invented.
class StaffSection extends StatefulWidget {
  final ChildModel child;
  final AsyncValue<List<SessionModel>> sessions;
  final String Function(String id, String fallback) shortIdOrFallback;

  const StaffSection({
    super.key,
    required this.child,
    required this.sessions,
    required this.shortIdOrFallback,
  });

  @override
  State<StaffSection> createState() => _StaffSectionState();
}

class _StaffSectionState extends State<StaffSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final child = widget.child;

    final parentName =
        child.parentName ??
        widget.shortIdOrFallback(child.parentId, 'Not assigned');
    final parentPhone = child.parentPhone ?? '—';

    final therapists = child.therapists;
    final visibleTherapists = _expanded
        ? therapists
        : therapists.take(2).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'CARE TEAM',
          style: TextStyle(
            fontSize: r.sp(10.5),
            fontWeight: FontWeight.w700,
            letterSpacing: .4,
            color: AppColors.textSecondary,
          ),
        ),
        r.gapH(8, tablet: 9, desktop: 9),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border.all(color: AppColors.divider),
            borderRadius: r.borderRadius(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (therapists.isEmpty)
                Padding(
                  padding: r.allPadding(11, tablet: 12, desktop: 12),
                  child: Text(
                    'No therapist assigned yet',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: r.sp(11.5),
                    ),
                  ),
                )
              else ...[
                ...visibleTherapists.map((t) {
                  final name =
                      t.therapistName ??
                      widget.shortIdOrFallback(t.therapistId, 'Not assigned');
                  final schedule = t.schedule;
                  return _TeamRow(
                    r: r,
                    avatarText: name.isNotEmpty ? name[0].toUpperCase() : '?',
                    avatarColor: AppColors.mintGreen,
                    name: toTitleCase(name),
                    role: t.therapyLabel,
                    details: [
                      if (schedule != null)
                        MapEntry(
                          'Schedule',
                          '${schedule.daysLabel} · ${schedule.timeLabel}',
                        ),
                      if (schedule != null)
                        MapEntry(
                          'Mode',
                          schedule.enrollmentMode == 'online'
                              ? 'Online'
                              : 'Offline',
                        ),
                      MapEntry('Phone', t.therapistPhone ?? '—'),
                    ],
                  );
                }),
                if (therapists.length > 2)
                  Padding(
                    padding: r.symmetricPadding(
                      horizontal: 11,
                      vertical: 8,
                      horizontalTablet: 12,
                      verticalTablet: 9,
                      horizontalDesktop: 12,
                      verticalDesktop: 9,
                    ),
                    child: InkWell(
                      borderRadius: r.borderRadius(8),
                      onTap: () => setState(() => _expanded = !_expanded),
                      child: Text(
                        _expanded
                            ? 'Show less'
                            : '+${therapists.length - 2} more',
                        style: TextStyle(
                          color: AppColors.primaryBlue,
                          fontWeight: FontWeight.w600,
                          fontSize: r.sp(11.5),
                        ),
                      ),
                    ),
                  ),
              ],
              _TeamRow(
                r: r,
                avatarText: parentName.isNotEmpty
                    ? parentName[0].toUpperCase()
                    : '?',
                avatarColor: AppColors.warmYellow,
                name: toTitleCase(parentName),
                role: parentPhone,
                isLast: true,
                details: [
                  const MapEntry('Relation', 'Primary guardian'),
                  MapEntry('Phone', parentPhone),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One "avatar-initial + name + trailing label" row — the shared shape
/// both a therapist and the parent render as — that now also expands in
/// place to show a small detail panel (approved "Care Team Accordion"
/// design). Bounded widths + `Expanded`/ellipsis throughout, both in the
/// collapsed row and the detail panel, so nothing here can push past the
/// card's own width on a narrow device no matter how long a name, therapy
/// type, or schedule string is.
class _TeamRow extends StatefulWidget {
  final Responsive r;
  final String avatarText;
  final Color avatarColor;
  final String name;
  final String role;
  final bool isLast;
  final List<MapEntry<String, String>> details;

  const _TeamRow({
    required this.r,
    required this.avatarText,
    required this.avatarColor,
    required this.name,
    required this.role,
    required this.details,
    this.isLast = false,
  });

  @override
  State<_TeamRow> createState() => _TeamRowState();
}

class _TeamRowState extends State<_TeamRow> {
  bool _open = false;

  void _toggle() => setState(() => _open = !_open);

  @override
  Widget build(BuildContext context) {
    final r = widget.r;

    return Container(
      decoration: BoxDecoration(
        border: widget.isLast
            ? null
            : Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: _toggle,
            child: Padding(
              padding: r.symmetricPadding(
                horizontal: 11,
                vertical: 9,
                horizontalTablet: 12,
                verticalTablet: 10,
                horizontalDesktop: 12,
                verticalDesktop: 10,
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: r.avatar(14, tablet: 15, desktop: 15),
                    backgroundColor: widget.avatarColor.withValues(alpha: .18),
                    child: Text(
                      widget.avatarText,
                      style: TextStyle(
                        color: widget.avatarColor,
                        fontWeight: FontWeight.bold,
                        fontSize: r.sp(11),
                      ),
                    ),
                  ),
                  r.gapW(9),
                  Expanded(
                    child: Text(
                      widget.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: r.sp(12.5),
                      ),
                    ),
                  ),
                  r.gapW(6),
                  // Fixed-width slot so swapping between the trailing
                  // label and the "−" never shifts the row's layout —
                  // same footprint the plain label used before.
                  SizedBox(
                    width: r.w(96, tablet: 120, desktop: 130),
                    height: r.h(20),
                    child: Stack(
                      alignment: Alignment.centerRight,
                      children: [
                        AnimatedOpacity(
                          opacity: _open ? 0 : 1,
                          duration: const Duration(milliseconds: 180),
                          child: Text(
                            widget.role.isEmpty ? '—' : widget.role,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: r.sp(11),
                            ),
                          ),
                        ),
                        AnimatedScale(
                          scale: _open ? 1 : 0.6,
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutBack,
                          child: AnimatedOpacity(
                            opacity: _open ? 1 : 0,
                            duration: const Duration(milliseconds: 180),
                            child: Container(
                              width: r.w(20),
                              height: r.w(20),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.primaryBlue.withValues(
                                  alpha: .12,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                '−',
                                style: TextStyle(
                                  color: AppColors.primaryBlue,
                                  fontWeight: FontWeight.bold,
                                  fontSize: r.sp(14),
                                  height: 1,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // "Move it back": collapsing is the exact same transition in
          // reverse — no separate close animation to maintain.
          ClipRect(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _open
                  ? _TeamRowDetail(r: r, details: widget.details)
                  : const SizedBox(width: double.infinity),
            ),
          ),
        ],
      ),
    );
  }
}

/// The revealed detail panel — a small label/value list, indented under
/// the name so it visually belongs to the row above it. Every value is
/// `Expanded` + ellipsis, so a long schedule string or phone number
/// truncates instead of overflowing the card on a narrow device.
class _TeamRowDetail extends StatelessWidget {
  final Responsive r;
  final List<MapEntry<String, String>> details;

  const _TeamRowDetail({required this.r, required this.details});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        r.w(49, tablet: 53, desktop: 53),
        0,
        r.w(11, tablet: 12, desktop: 12),
        r.h(11, tablet: 12, desktop: 12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final d in details)
            Padding(
              padding: EdgeInsets.only(top: r.h(6)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: r.w(64, tablet: 72, desktop: 72),
                    child: Text(
                      d.key.toUpperCase(),
                      style: TextStyle(
                        fontSize: r.sp(9),
                        fontWeight: FontWeight.w700,
                        letterSpacing: .3,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      d.value,
                      textAlign: TextAlign.right,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: r.sp(11.5),
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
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
