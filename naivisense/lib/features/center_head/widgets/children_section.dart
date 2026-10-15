import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:naivisense/data/models/child.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/state_widgets.dart' as sw;
import 'child_admin_card.dart';

const _severityFilters = ['All', 'Mild', 'Moderate', 'Severe'];

/// Children Management — the Centre Head's full-roster view. Search and
/// the severity filter are both client-side over the already-fetched
/// `GET /children` list (no new endpoint or query param — the same data
/// this section already had, just filterable). Card content/shape moved
/// to `ChildAdminCard`'s own file; this widget owns the section header,
/// search/filter bar, and the responsive grid (1/2/3 columns
/// mobile/tablet/desktop, unchanged from before — that part was already
/// correct).
class ChildrenSection extends StatefulWidget {
  final AsyncValue<List<ChildModel>> children;

  const ChildrenSection({super.key, required this.children});

  @override
  State<ChildrenSection> createState() => _ChildrenSectionState();
}

class _ChildrenSectionState extends State<ChildrenSection> {
  String _query = '';
  String _severity = 'All';

  List<ChildModel> _filter(List<ChildModel> list) {
    final q = _query.trim().toLowerCase();

    return list.where((c) {
      final matchesSeverity =
          _severity == 'All' ||
          c.severity.toLowerCase() == _severity.toLowerCase();

      if (!matchesSeverity) return false;
      if (q.isEmpty) return true;

      final haystack = [
        c.name,
        c.parentName ?? '',
        ...c.therapists.map((t) => t.therapistName ?? ''),
      ].join(' ').toLowerCase();

      return haystack.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Children',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontSize: r.sp(20, tablet: 24, desktop: 26),
            fontWeight: FontWeight.w700,
          ),
        ),

        r.gapH(4),

        widget.children.when(
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
          data: (list) => Text(
            '${list.length} ${list.length == 1 ? 'child' : 'children'} at your centre',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: r.sp(12.5, tablet: 13, desktop: 13.5),
            ),
          ),
        ),

        r.gapH(14, tablet: 16, desktop: 18),

        Row(
          children: [
            Expanded(
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Search by child, parent or therapist',
                  prefixIcon: Icon(Icons.search, size: r.icon(20)),
                  isDense: true,
                  contentPadding: r.symmetricPadding(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
                style: TextStyle(fontSize: r.sp(13.5, tablet: 14, desktop: 14)),
              ),
            ),

            r.gapW(10, tablet: 12, desktop: 12),

            DropdownButtonHideUnderline(
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: r.w(10, tablet: 12, desktop: 12),
                ),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.divider),
                  borderRadius: r.borderRadius(12),
                ),
                child: DropdownButton<String>(
                  value: _severity,
                  onChanged: (v) => setState(() => _severity = v ?? 'All'),
                  items: _severityFilters
                      .map(
                        (s) => DropdownMenuItem(
                          value: s,
                          child: Text(s, style: TextStyle(fontSize: r.sp(13))),
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          ],
        ),

        r.gapH(14, tablet: 16, desktop: 18),

        widget.children.when(
          loading: () => const sw.LoadingWidget(),

          error: (e, _) =>
              sw.ErrorWidget(message: ErrorHandlerService.handle(e).message),

          data: (list) {
            if (list.isEmpty) {
              return const sw.EmptyWidget(
                message: 'No children enrolled yet',
                icon: Icons.child_care,
              );
            }

            final filtered = _filter(list);

            if (filtered.isEmpty) {
              return sw.EmptyWidget(
                message: _query.isEmpty
                    ? 'No children match "$_severity" severity'
                    : 'No children match "$_query"',
                icon: Icons.search_off,
              );
            }

            // A fixed-`childAspectRatio` `GridView` forces every cell to
            // the *same* height regardless of a card's real content —
            // the confirmed bug behind `ChildAdminCard` needing its own
            // internal `SingleChildScrollView` just to keep taller cards
            // (more diagnoses, more assigned therapists, a longer parent
            // name) from overflowing that fixed cell height instead of
            // just showing everything. `MasonryGridView` sizes each cell
            // to its own content instead — same content-sized-grid fix
            // already used by `TherapistsSection`/`ParentsSection` for
            // this exact situation. 1 column at mobile behaves the same
            // as the plain `Column` this replaced (no row-neighbor to
            // align height with there either way).
            return MasonryGridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),

              crossAxisCount: r.isDesktop
                  ? 3
                  : r.isTablet
                  ? 2
                  : 1,

              mainAxisSpacing: r.h(14, tablet: 16, desktop: 16),
              crossAxisSpacing: r.w(14, tablet: 16, desktop: 16),

              itemCount: filtered.length,

              itemBuilder: (context, index) =>
                  ChildAdminCard(child: filtered[index], compact: r.isMobile),
            );
          },
        ),
      ],
    );
  }
}
