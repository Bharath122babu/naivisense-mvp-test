import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';

/// A small titled bullet list, shared by [ActivePlanSection] (Home Plan)
/// and [DietPlanSection] (Diet Chart) for guidelines, dos/don'ts, safety
/// notes, and caregiver instructions — sections the backend already
/// returns but this report previously never rendered.
///
/// [tint]/[background] are additive and default to the original plain
/// look (no wrapping box, blue icon) — Diet Chart's existing usage is
/// unaffected. The redesigned Home Plan's Program Guidance passes a real
/// tint per category (mint for Do's, coral for Don'ts/Safety, amber for
/// Caregiver Instructions) so "do this" and "danger" read differently at
/// a glance, not just as identical plain lists.
///
/// [collapsible] is also additive and defaults to `false` (unchanged
/// behavior everywhere else). Tablet/desktop's Program Guidance passes
/// `true` so each section (Do's, Don'ts, Safety, Notes, ...) can be
/// collapsed independently instead of always taking up the full column —
/// mobile keeps its existing single outer toggle for the whole guidance
/// panel and never sets this.
class PlanBulletSection extends StatefulWidget {
  final String title;
  final IconData icon;
  final List<String> items;
  final Color? tint;
  final Color? background;
  final bool collapsible;

  const PlanBulletSection({
    super.key,
    required this.title,
    required this.icon,
    required this.items,
    this.tint,
    this.background,
    this.collapsible = false,
  });

  @override
  State<PlanBulletSection> createState() => _PlanBulletSectionState();
}

class _PlanBulletSectionState extends State<PlanBulletSection> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final accent = widget.tint ?? AppColors.primaryBlue;

    final header = Row(
      children: [
        Icon(
          widget.icon,
          size: r.icon(14, tablet: 15, desktop: 16),
          color: accent,
        ),
        r.gapW(6),
        Expanded(
          child: Text(
            widget.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: r.sp(12.5, tablet: 13.5, desktop: 14),
              color: widget.tint != null ? accent : null,
            ),
          ),
        ),
        if (widget.collapsible)
          AnimatedRotation(
            turns: _open ? .5 : 0,
            duration: const Duration(milliseconds: 220),
            child: Icon(
              Icons.keyboard_arrow_down,
              size: r.icon(16),
              color: AppColors.textSecondary,
            ),
          ),
      ],
    );

    final bulletList = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        r.gapH(6, tablet: 7, desktop: 8),
        ...widget.items.map(
          (text) => Padding(
            padding: EdgeInsets.only(bottom: r.h(4, tablet: 5, desktop: 5)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.only(top: r.h(6)),
                  child: Container(
                    width: 4,
                    height: 4,
                    decoration: const BoxDecoration(
                      color: AppColors.textSecondary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                r.gapW(8),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: r.sp(12, tablet: 12.5, desktop: 13),
                      color: AppColors.textSecondary,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        widget.collapsible
            ? InkWell(
                onTap: () => setState(() => _open = !_open),
                child: header,
              )
            : header,
        ClipRect(
          child: AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _open ? bulletList : const SizedBox(width: double.infinity),
          ),
        ),
      ],
    );

    if (widget.background == null) return content;

    return Container(
      width: double.infinity,
      padding: r.allPadding(12, tablet: 13, desktop: 13),
      decoration: BoxDecoration(
        color: widget.background,
        borderRadius: r.borderRadius(12),
      ),
      child: content,
    );
  }
}
