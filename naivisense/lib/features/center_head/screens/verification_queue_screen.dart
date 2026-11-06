import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/data/repositories/verification_repository.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/naivi_refresh_indicator.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/state_widgets.dart' as sw;
import '../providers/center_head_provider.dart';
import '../providers/verification_provider.dart';
import '../widgets/verification_type_group.dart';

/// Direction A — Grouped Review Board (picked by the user from 2 mockup
/// directions): submissions grouped into Home Task / Diet / Attendance
/// sections instead of one flat list, with a search box and an
/// oldest/newest sort, both client-side over the already-fetched
/// `verificationListProvider` list (no new query param, no backend
/// change). Child names are still resolved against the already-fetched
/// `centerChildrenProvider` list — the backend never populates
/// `child_id` — same as before.
class VerificationQueueScreen extends ConsumerStatefulWidget {
  const VerificationQueueScreen({super.key});

  @override
  ConsumerState<VerificationQueueScreen> createState() => _VerificationQueueScreenState();
}

// Fixed section order, matching `VerificationItem.typeLabel`'s own order.
const _kTypeOrder = ['home', 'diet', 'attendance'];

class _VerificationQueueScreenState extends ConsumerState<VerificationQueueScreen> {
  String _query = '';
  bool _oldestFirst = true;

  String _shortId(String id) => id.isEmpty ? 'Unknown child' : (id.length <= 8 ? id : id.substring(0, 8));

  Widget _searchField(Responsive r) {
    return TextField(
      onChanged: (v) => setState(() => _query = v),
      decoration: InputDecoration(
        hintText: 'Search by child',
        prefixIcon: Icon(Icons.search, size: r.icon(19)),
        isDense: true,
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: r.symmetricPadding(horizontal: 14, vertical: 11),
        border: OutlineInputBorder(borderRadius: r.borderRadius(11), borderSide: const BorderSide(color: AppColors.divider)),
        enabledBorder: OutlineInputBorder(borderRadius: r.borderRadius(11), borderSide: const BorderSide(color: AppColors.divider)),
        focusedBorder: OutlineInputBorder(borderRadius: r.borderRadius(11), borderSide: const BorderSide(color: AppColors.primaryBlue, width: 1.5)),
      ),
      style: TextStyle(fontSize: r.sp(13, tablet: 13.5, desktop: 13.5)),
    );
  }

  Map<String, List<VerificationItem>> _filterAndGroup(
    List<VerificationItem> list,
    String Function(String) childName,
  ) {
    final q = _query.trim().toLowerCase();

    final filtered = q.isEmpty
        ? list
        : list.where((v) => childName(v.childId).toLowerCase().contains(q)).toList();

    final grouped = <String, List<VerificationItem>>{};
    for (final type in _kTypeOrder) {
      final items = filtered.where((v) => v.logType == type).toList()
        ..sort((a, b) => _oldestFirst ? a.createdAt.compareTo(b.createdAt) : b.createdAt.compareTo(a.createdAt));
      if (items.isNotEmpty) grouped[type] = items;
    }
    return grouped;
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final items = ref.watch(verificationListProvider);
    final children = ref.watch(centerChildrenProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(verificationListProvider);
            ref.invalidate(centerChildrenProvider);
          },
          // `Align(topCenter)`, not `Center` — a `SingleChildScrollView`
          // sizes to its actual content height when that's shorter than
          // the screen (it doesn't stretch to fill), so `Center` was
          // vertically centering the whole card whenever there weren't
          // many submissions, showing as a big gap above the header.
          // `Align(topCenter)` still centers horizontally (via the
          // `ConstrainedBox` maxWidth) but pins content to the top.
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: r.isDesktop ? 1180 : r.maxWidth),
              child: SingleChildScrollView(
                padding: r.allPadding(16, tablet: 20, desktop: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // A plain back button + title, blended into the
                    // content instead of a separate Material `AppBar`
                    // band — that extra band plus this same padding was
                    // stacking into a much bigger gap above the content
                    // than the approved design shows.
                    Row(
                      children: [
                        InkWell(
                          onTap: () => Navigator.of(context).pop(),
                          borderRadius: r.borderRadius(8),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(Icons.arrow_back, size: r.icon(22), color: AppColors.textPrimary),
                          ),
                        ),
                        r.gapW(8),
                        Expanded(
                          child: Text(
                            'Verification Queue',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: r.sp(19, tablet: 21, desktop: 23)),
                          ),
                        ),
                      ],
                    ),

                    r.gapH(12, tablet: 14, desktop: 16),

                  items.when(
                    loading: () => const SizedBox.shrink(),
                    error: (_, _) => const SizedBox.shrink(),
                    data: (list) => Text(
                      '${list.length} ${list.length == 1 ? 'submission' : 'submissions'} awaiting review',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: r.sp(12.5, tablet: 13, desktop: 13.5)),
                    ),
                  ),

                  r.gapH(14, tablet: 16, desktop: 18),

                  items.when(
                    loading: () => const sw.LoadingWidget(),
                    error: (e, _) => sw.ErrorWidget(message: ErrorHandlerService.handle(e).message,
                      onRetry: () => ref.invalidate(verificationListProvider)),
                    data: (list) {
                      if (list.isEmpty) {
                        return const sw.EmptyWidget(
                          message: 'No submissions to verify',
                          icon: Icons.fact_check_outlined,
                        );
                      }

                      String childName(String childId) {
                        final match = children.valueOrNull?.where((c) => c.id == childId);
                        if (match == null || match.isEmpty) return _shortId(childId);
                        final name = match.first.name;
                        return name.isEmpty ? _shortId(childId) : name;
                      }

                      final grouped = _filterAndGroup(list, childName);

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              // Bounded width on tablet/desktop, matching
                              // the approved design's proportions — was
                              // `Expanded`, which stretched it to fill
                              // nearly the whole toolbar row. Mobile
                              // keeps `Expanded` (little width to spare
                              // there anyway).
                              r.isMobile
                                  ? Expanded(child: _searchField(r))
                                  : SizedBox(width: r.isDesktop ? 320 : 280, child: _searchField(r)),
                              r.gapW(8),
                              InkWell(
                                onTap: () => setState(() => _oldestFirst = !_oldestFirst),
                                borderRadius: r.borderRadius(10),
                                child: Container(
                                  height: r.h(42, tablet: 44, desktop: 44),
                                  padding: EdgeInsets.symmetric(horizontal: r.w(12, tablet: 14, desktop: 14)),
                                  decoration: BoxDecoration(border: Border.all(color: AppColors.divider), borderRadius: r.borderRadius(10)),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _oldestFirst ? 'Oldest first' : 'Newest first',
                                        style: TextStyle(fontSize: r.sp(12.5, tablet: 13, desktop: 13), fontWeight: FontWeight.w500),
                                      ),
                                      r.gapW(6),
                                      Icon(Icons.swap_vert, size: r.icon(16), color: AppColors.textSecondary),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),

                          r.gapH(18, tablet: 20, desktop: 20),

                          if (grouped.isEmpty)
                            sw.EmptyWidget(message: 'No submissions match "$_query"', icon: Icons.search_off)
                          else if (r.isDesktop)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final type in grouped.keys) ...[
                                  Expanded(
                                    child: VerificationTypeGroup(
                                      logType: type,
                                      items: grouped[type]!,
                                      childName: childName,
                                    ),
                                  ),
                                  if (type != grouped.keys.last) r.gapW(20),
                                ],
                              ],
                            )
                          else
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final type in grouped.keys) ...[
                                  VerificationTypeGroup(
                                    logType: type,
                                    items: grouped[type]!,
                                    childName: childName,
                                    crossAxisCount: r.isTablet ? 2 : 1,
                                  ),
                                  if (type != grouped.keys.last) r.gapH(22, tablet: 24, desktop: 24),
                                ],
                              ],
                            ),
                        ],
                      );
                    },
                  ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
