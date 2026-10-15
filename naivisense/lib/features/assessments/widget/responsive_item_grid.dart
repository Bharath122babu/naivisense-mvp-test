import 'package:flutter/material.dart';

/// Reusable responsive question layout for the assessment wizard — lays
/// [children] out in as many equal-width columns as comfortably fit the
/// available width, derived from [minItemWidth] rather than a hard
/// mobile/tablet/desktop switch, so a smaller laptop naturally settles at
/// fewer columns than a wide desktop monitor. [maxColumns] caps how far a
/// given question type is allowed to go (a simple toggle can go wider than
/// a question with a slider + text field, say) even on very wide screens.
///
/// Single column (the common mobile case) skips the width math entirely,
/// matching plain full-width stacking.
class ResponsiveItemGrid extends StatelessWidget {
  const ResponsiveItemGrid({
    super.key,
    required this.children,
    required this.minItemWidth,
    this.maxColumns = 3,
    this.spacing = 16,
  });

  final List<Widget> children;
  final double minItemWidth;
  final int maxColumns;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : minItemWidth;

        final columns = ((availableWidth + spacing) / (minItemWidth + spacing))
            .floor()
            .clamp(1, maxColumns);

        // Single column: each item card already carries its own bottom
        // margin (matching the plain-list layout this replaces), so no
        // extra gap is added here on top of it.
        if (columns <= 1) {
          return Column(children: children);
        }

        final itemWidth = (availableWidth - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final child in children) SizedBox(width: itemWidth, child: child),
          ],
        );
      },
    );
  }
}
