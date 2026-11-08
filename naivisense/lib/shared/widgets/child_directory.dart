import 'package:flutter/material.dart';
import '../../data/models/child.dart';

/// Bounds rendered cards, not the number of children an account can access.
/// Search covers the whole authorized directory before applying the page.
class ChildDirectory extends StatefulWidget {
  final List<ChildModel> children;
  final Widget Function(ChildModel child) cardBuilder;
  const ChildDirectory({
    super.key,
    required this.children,
    required this.cardBuilder,
  });
  @override
  State<ChildDirectory> createState() => _ChildDirectoryState();
}

class _ChildDirectoryState extends State<ChildDirectory> {
  final _search = TextEditingController();
  int _page = 0;
  static const _size = 6;
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final matches = widget.children
        .where(
          (child) => '${child.name} ${child.parentName ?? ''}'
              .toLowerCase()
              .contains(query),
        )
        .toList();
    final pages = (matches.length / _size).ceil();
    final page = _page.clamp(0, pages > 0 ? pages - 1 : 0);
    final start = page * _size;
    final shown = matches.skip(start).take(_size).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _search,
          decoration: InputDecoration(
            labelText: 'Find a child',
            hintText: 'Search child or parent name',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear child search',
                    onPressed: () => setState(() {
                      _search.clear();
                      _page = 0;
                    }),
                    icon: const Icon(Icons.close),
                  ),
          ),
          onChanged: (_) => setState(() => _page = 0),
        ),
        const SizedBox(height: 12),
        Text(
          matches.isEmpty
              ? 'No children match your search.'
              : '${start + 1}–${start + shown.length} of ${matches.length} children',
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
            final columns = largeText || constraints.maxWidth < 650
                ? 1
                : constraints.maxWidth < 1150
                ? 2
                : 3;
            final width = (constraints.maxWidth - 16 * (columns - 1)) / columns;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final child in shown)
                  SizedBox(
                    key: ValueKey(child.id),
                    width: width,
                    child: widget.cardBuilder(child),
                  ),
              ],
            );
          },
        ),
        if (pages > 1)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: page == 0
                      ? null
                      : () => setState(() => _page = page - 1),
                  icon: const Icon(Icons.chevron_left),
                  label: const Text('Previous children'),
                ),
                Text('Page ${page + 1} of $pages'),
                OutlinedButton.icon(
                  onPressed: page + 1 >= pages
                      ? null
                      : () => setState(() => _page = page + 1),
                  icon: const Icon(Icons.chevron_right),
                  label: const Text('Next children'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
