import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';

/// Shared bullet item widget supporting both standard bullet points and custom icons.
class BulletItem extends StatelessWidget {
  final String text;
  final IconData? icon;
  final TextStyle? style;

  const BulletItem({
    super.key,
    required this.text,
    this.icon,
    this.style,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: icon != null ? 7 : 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 17, color: Colors.grey.shade700),
            const SizedBox(width: 8),
          ] else
            const Text('•  '),
          Expanded(
            child: Text(
              text,
              style: style ??
                  (icon != null
                      ? const TextStyle(fontSize: 13)
                      : const TextStyle(
                          color: AppColors.textSecondary,
                          height: 1.4,
                        )),
            ),
          ),
        ],
      ),
    );
  }
}
