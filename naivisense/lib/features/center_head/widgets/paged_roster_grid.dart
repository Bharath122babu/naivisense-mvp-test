import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import '../../../core/utils/responsive.dart';

/// A bounded page shares the surrounding scroll owner; never nests a scroll area.
class PagedRosterGrid<T> extends StatefulWidget {
  final List<T> items;
  final Widget Function(BuildContext, T) itemBuilder;
  const PagedRosterGrid({
    super.key,
    required this.items,
    required this.itemBuilder,
  });
  @override
  State<PagedRosterGrid<T>> createState() => _PagedRosterGridState<T>();
}

class _PagedRosterGridState<T> extends State<PagedRosterGrid<T>> {
  int _page = 0;
  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final pageSize = r.isMobile ? 3 : 6;
    final pages = (widget.items.length / pageSize).ceil().clamp(1, 1000000);
    _page = _page.clamp(0, pages - 1);
    final start = _page * pageSize;
    final visible = widget.items.skip(start).take(pageSize).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MasonryGridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: r.isDesktop
              ? 3
              : r.isTablet
              ? 2
              : 1,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          itemCount: visible.length,
          itemBuilder: (context, index) =>
              widget.itemBuilder(context, visible[index]),
        ),
        if (pages > 1)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(
                  '${start + 1}–${start + visible.length} of ${widget.items.length}',
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Previous page',
                      onPressed: _page == 0
                          ? null
                          : () => setState(() => _page--),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Text('${_page + 1} / $pages'),
                    IconButton(
                      tooltip: 'Next page',
                      onPressed: _page + 1 == pages
                          ? null
                          : () => setState(() => _page++),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}
