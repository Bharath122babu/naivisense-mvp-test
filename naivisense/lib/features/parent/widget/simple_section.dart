import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

class SimpleSection extends StatelessWidget {
  const SimpleSection({
    super.key,
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: AppColors.primaryBlue),
            const SizedBox(width: 7),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),

        const SizedBox(height: 8),

        ...children,
      ],
    );
  }
}
