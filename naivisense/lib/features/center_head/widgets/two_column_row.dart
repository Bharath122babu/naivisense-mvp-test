import 'package:flutter/material.dart';
import 'package:naivisense/core/utils/responsive.dart';

/// Stacks two fields on mobile, places them side by side (equal width) on
/// tablet/desktop. Standardizes a pattern that was previously hand-rolled
/// per-file/per-step (`twoCol()` closures, inline `ui.isMobile ? Column :
/// Row` branches) — same visual result, one shared widget instead of
/// several duplicated copies.
class TwoColumnRow extends StatelessWidget {
  final Widget left;
  final Widget right;
  final CrossAxisAlignment crossAxisAlignment;

  const TwoColumnRow({
    super.key,
    required this.left,
    required this.right,
    this.crossAxisAlignment = CrossAxisAlignment.start,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 560 ||
            MediaQuery.textScalerOf(context).scale(1) > 1.3) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [left, r.gapH(18), right],
          );
        }
        return Row(
          crossAxisAlignment: crossAxisAlignment,
          children: [
            Expanded(child: left),
            r.gapW(16, tablet: 18, desktop: 20),
            Expanded(child: right),
          ],
        );
      },
    );
  }
}
