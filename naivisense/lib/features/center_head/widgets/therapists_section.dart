import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:naivisense/data/models/therapist_overview.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/state_widgets.dart' as sw;
import 'therapist_admin_card.dart';

/// Therapist Management — same search idiom as Children Management's own
/// `ChildrenSection`: client-side filtering over the already-fetched
/// `GET /users/therapists-overview` list, no new endpoint. No status
/// filter (unlike Children's severity filter) since therapists carry no
/// status/active field in the backend response — nothing to filter by
/// that isn't invented.
class TherapistsSection extends StatefulWidget {
  final AsyncValue<List<TherapistOverview>> therapists;

  const TherapistsSection({super.key, required this.therapists});

  @override
  State<TherapistsSection> createState() => _TherapistsSectionState();
}

class _TherapistsSectionState extends State<TherapistsSection> {
  String _query = '';

  List<TherapistOverview> _filter(List<TherapistOverview> list) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return list;

    return list.where((t) {
      final haystack = [
        t.name,
        t.qualification,
        ...t.specialties,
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
          'Therapists',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontSize: r.sp(20, tablet: 24, desktop: 26),
            fontWeight: FontWeight.w700,
          ),
        ),

        r.gapH(4),

        widget.therapists.when(
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
          data: (list) => Text(
            '${list.length} ${list.length == 1 ? 'therapist' : 'therapists'} at your centre',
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
            hintText: 'Search by name, qualification or specialty',
            prefixIcon: Icon(Icons.search, size: r.icon(20)),
            isDense: true,
            contentPadding: r.symmetricPadding(horizontal: 14, vertical: 12),
          ),
          style: TextStyle(fontSize: r.sp(13.5, tablet: 14, desktop: 14)),
        ),

        r.gapH(14, tablet: 16, desktop: 18),

        widget.therapists.when(
          loading: () => const sw.LoadingWidget(),

          error: (e, _) =>
              sw.ErrorWidget(message: ErrorHandlerService.handle(e).message),

          data: (list) {
            if (list.isEmpty) {
              return const sw.EmptyWidget(
                message: 'No therapists registered yet',
                icon: Icons.medical_services_outlined,
              );
            }

            final filtered = _filter(list);

            if (filtered.isEmpty) {
              return sw.EmptyWidget(
                message: 'No therapists match "$_query"',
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

              itemBuilder: (context, index) => TherapistAdminCard(
                therapist: filtered[index],
                compact: r.isMobile,
              ),
            );
          },
        ),
      ],
    );
  }
}
