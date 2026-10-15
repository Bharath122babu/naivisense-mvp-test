import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/user.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/state_widgets.dart' as sw;
import 'parent_admin_card.dart';

/// Parent Management — same search idiom as Children/Therapist
/// Management: client-side filtering over the already-fetched
/// `GET /users/staff?role=parent` list (`allParentsProvider`) and the
/// already-fetched `GET /children` list (`centerChildrenProvider`, also
/// used to derive each parent's linked children) — no new endpoint, no
/// new fetch. No extra filter beyond search: parents carry no field
/// (severity, status beyond active/inactive already shown on the card)
/// that would support one without inventing data.
class ParentsSection extends StatefulWidget {
  final AsyncValue<List<UserModel>> parents;
  final AsyncValue<List<ChildModel>> children;

  const ParentsSection({
    super.key,
    required this.parents,
    required this.children,
  });

  @override
  State<ParentsSection> createState() => _ParentsSectionState();
}

class _ParentsSectionState extends State<ParentsSection> {
  String _query = '';

  List<UserModel> _filter(List<UserModel> list, List<ChildModel> allChildren) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return list;

    return list.where((p) {
      final linkedChildren = allChildren
          .where((c) => c.parentId == p.id)
          .map((c) => c.name);
      final haystack = [
        p.name,
        p.phone,
        p.email ?? '',
        ...linkedChildren,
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
          'Parents',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontSize: r.sp(20, tablet: 24, desktop: 26),
            fontWeight: FontWeight.w700,
          ),
        ),

        r.gapH(4),

        widget.parents.when(
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
          data: (list) => Text(
            '${list.length} ${list.length == 1 ? 'parent' : 'parents'} at your centre',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: r.sp(12.5, tablet: 13, desktop: 13.5),
            ),
          ),
        ),

        r.gapH(14, tablet: 16, desktop: 18),

        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: 'Search by name, phone, email or child',
            prefixIcon: Icon(Icons.search, size: r.icon(20)),
            isDense: true,
            contentPadding: r.symmetricPadding(horizontal: 14, vertical: 12),
          ),
          style: TextStyle(fontSize: r.sp(13.5, tablet: 14, desktop: 14)),
        ),

        r.gapH(14, tablet: 16, desktop: 18),

        widget.parents.when(
          loading: () => const sw.LoadingWidget(),

          error: (e, _) =>
              sw.ErrorWidget(message: ErrorHandlerService.handle(e).message),

          data: (parentList) {
            if (parentList.isEmpty) {
              return const sw.EmptyWidget(
                message: 'No parents registered yet',
                icon: Icons.people_outline,
              );
            }

            return widget.children.when(
              loading: () => const sw.LoadingWidget(),
              error: (e, _) => sw.ErrorWidget(
                message: ErrorHandlerService.handle(e).message,
              ),
              data: (allChildren) {
                final filtered = _filter(parentList, allChildren);

                if (filtered.isEmpty) {
                  return sw.EmptyWidget(
                    message: 'No parents match "$_query"',
                    icon: Icons.search_off,
                  );
                }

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

                  itemBuilder: (context, index) {
                    final parent = filtered[index];
                    final parentChildren = allChildren
                        .where((c) => c.parentId == parent.id)
                        .toList();
                    return ParentAdminCard(
                      parent: parent,
                      children: parentChildren,
                      compact: r.isMobile,
                    );
                  },
                );
              },
            );
          },
        ),
      ],
    );
  }
}
