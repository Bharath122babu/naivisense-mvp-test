import 'package:flutter/material.dart';
import 'package:naivisense/core/utils/responsive.dart';

class ResponsiveFieldPair extends StatelessWidget {
  const ResponsiveFieldPair({
    super.key,
    required this.first,
    required this.second,
    this.firstFlex = 1,
    this.secondFlex = 1,
  });

  final Widget first;
  final Widget second;
  final int firstFlex;
  final int secondFlex;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: firstFlex, child: first),
        r.gapW(1.2, tablet: 1.4, desktop: 1.6),
        Expanded(flex: secondFlex, child: second),
      ],
    );
  }
}
