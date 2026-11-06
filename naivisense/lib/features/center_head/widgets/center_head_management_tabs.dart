import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/therapist_overview.dart';
import 'package:naivisense/data/models/user.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import 'children_section.dart';
import 'parents_section.dart';
import 'therapists_section.dart';

/// The tabbed workspace from Concept 2: Therapist/Parent/Children
/// Management collapse into one panel with a segmented tab strip
/// instead of three permanently-stacked full sections. Each tab mounts
/// the existing `TherapistsSection`/`ParentsSection`/`ChildrenSection`
/// completely unmodified — same title, count line, own search box
/// (Children also keeps its severity filter), same responsive grid,
/// same loading/error/empty states.
///
/// Built lazily: Therapists is the default tab, so its (potentially
/// large) card grid is built immediately; Parents/Children start as an
/// empty placeholder and only get built the first time their tab is
/// opened — real, measurable first-paint savings, since building every
/// `TherapistAdminCard`/`ParentAdminCard`/`ChildAdminCard` for all
/// three sections up front is wasted work when only one is ever shown
/// at a time. Note this is a UI-build optimization, not a network one:
/// the underlying `therapists`/`parents`/`children` lists are fetched
/// by the dashboard regardless (its own stat tiles need the same
/// counts immediately), so opening a tab for the first time never
/// triggers a new request — it only builds the grid from data that was
/// already loading in the background. Once a tab has been opened once,
/// it's added to `_visited` and stays there — an `IndexedStack` keeps
/// it mounted from then on (never rebuilt, and any half-typed search
/// text in it survives switching away and back), exactly like a tab
/// that was visible from the start.
class CenterHeadManagementTabs extends StatefulWidget {
  final AsyncValue<List<TherapistOverview>> therapists;
  final AsyncValue<List<UserModel>> parents;
  final AsyncValue<List<ChildModel>> children;

  const CenterHeadManagementTabs({
    super.key,
    required this.therapists,
    required this.parents,
    required this.children,
  });

  @override
  State<CenterHeadManagementTabs> createState() =>
      _CenterHeadManagementTabsState();
}

class _CenterHeadManagementTabsState extends State<CenterHeadManagementTabs> {
  int _tab = 0;
  final Set<int> _built = {0};

  // Therapists (index 0) is the default tab, so it's real from the
  // first frame. Parents/Children join this set — permanently — the
  // first time their tab is opened; only indices in this set get the
  // real section widget below, everything else gets a cheap
  // placeholder that costs nothing to build.

  void _selectTab(int index) {
    setState(() {
      _tab = index;
      _built.add(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final therapistCount = widget.therapists.valueOrNull?.length ?? 0;
    final parentCount = widget.parents.valueOrNull?.length ?? 0;
    final childCount = widget.children.valueOrNull?.length ?? 0;

    return Container(
      width: double.infinity,
      padding: r.allPadding(16, tablet: 18, desktop: 20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(14, tablet: 16, desktop: 16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: EdgeInsets.all(r.w(4)),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: r.borderRadius(11),
            ),
            child: Row(
              children: [
                _TabChip(
                  label: 'Therapists',
                  count: therapistCount,
                  selected: _tab == 0,
                  r: r,
                  onTap: () => _selectTab(0),
                ),
                r.gapW(6),
                _TabChip(
                  label: 'Parents',
                  count: parentCount,
                  selected: _tab == 1,
                  r: r,
                  onTap: () => _selectTab(1),
                ),
                r.gapW(6),
                _TabChip(
                  label: 'Children',
                  count: childCount,
                  selected: _tab == 2,
                  r: r,
                  onTap: () => _selectTab(2),
                ),
              ],
            ),
          ),

          r.gapH(16, tablet: 18, desktop: 20),

          // Offstage preserves search/page state but contributes zero size.
          // IndexedStack instead retained the tallest directory's height.
          Stack(
            alignment: Alignment.topLeft,
            children: [
              if (_built.contains(0))
                Offstage(
                  offstage: _tab != 0,
                  child: TherapistsSection(therapists: widget.therapists),
                ),
              if (_built.contains(1))
                Offstage(
                  offstage: _tab != 1,
                  child: ParentsSection(
                    parents: widget.parents,
                    children: widget.children,
                  ),
                ),
              if (_built.contains(2))
                Offstage(
                  offstage: _tab != 2,
                  child: ChildrenSection(children: widget.children),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final Responsive r;
  final VoidCallback onTap;

  const _TabChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.r,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.centerHeadGradient.colors.first;

    return Expanded(
      child: Material(
        color: selected ? AppColors.surface : Colors.transparent,
        elevation: selected ? 1 : 0,
        shadowColor: Colors.black.withValues(alpha: .08),
        borderRadius: r.borderRadius(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: r.borderRadius(8),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: r.h(9)),
            child: Text(
              '$label · $count',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: r.sp(12.5, tablet: 13, desktop: 13),
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? accent : AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
