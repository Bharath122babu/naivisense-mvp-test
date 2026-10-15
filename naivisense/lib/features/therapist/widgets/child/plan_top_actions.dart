import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';

/// Shared top action row for Home Plan / Diet Plan — Regenerate (always)
/// plus Edit (only when an approved plan can be edited, i.e. not shown
/// while pending or while already editing). Rendered by BOTH the
/// read-only view (pending/approved) and the edit-mode widget, so
/// Regenerate is always reachable at the top regardless of state — the
/// exact requirement this turn is about ("Generate/Regenerate = TOP" in
/// every state, never bundled with Approve/Save/Cancel at the bottom).
/// `Wrap`-based so it reflows instead of overflowing on narrow widths.
class PlanTopActions extends StatelessWidget {
  const PlanTopActions({
    super.key,
    required this.loading,
    required this.onRegenerate,
    this.regenerateLabel = 'Regenerate',
    this.onEdit,
  });

  final bool loading;
  final VoidCallback? onRegenerate;
  final String regenerateLabel;

  /// Null hides the Edit button entirely — used for the pending state and
  /// while already editing.
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Wrap(
      spacing: r.w(10),
      runSpacing: r.h(8),
      children: [
        OutlinedButton.icon(
          onPressed: loading ? null : onRegenerate,
          icon: loading
              ? SizedBox(
                  width: r.icon(16),
                  height: r.icon(16),
                  child: const CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.auto_awesome, size: 18),
          label: Text(loading ? 'Generating...' : regenerateLabel),
        ),
        if (onEdit != null)
          OutlinedButton.icon(
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 18, color: AppColors.primaryBlue),
            label: const Text('Edit'),
          ),
      ],
    );
  }
}
