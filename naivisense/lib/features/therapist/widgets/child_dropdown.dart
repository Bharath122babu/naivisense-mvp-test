import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/core/utils/string_utils.dart';
import 'package:naivisense/data/models/child.dart';

class ChildDropdown extends StatelessWidget {
  final AsyncValue<List<ChildModel>> children;
  final String? selectedChildId;
  final ValueChanged<String?> onChanged;
  final VoidCallback? onRetry;

  const ChildDropdown({
    super.key,
    required this.children,
    required this.selectedChildId,
    required this.onChanged,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final responsive = Responsive(context);

    return children.when(
      loading: () => FormField<String>(
        validator: (_) => 'Wait for children to load',
        builder: (field) => Column(
          children: [
            const LinearProgressIndicator(),
            if (field.errorText != null) Text(field.errorText!),
          ],
        ),
      ),

      error: (e, _) => FormField<String>(
        validator: (_) => 'Children could not be loaded',
        builder: (_) => Column(
          children: [
            const Text(
              'Children could not be loaded',
              style: TextStyle(color: AppColors.softCoral),
            ),
            if (onRetry != null)
              TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),

      data: (list) {
        return DropdownButtonFormField<String>(
          isExpanded: true,
          itemHeight: null,
          key: ValueKey(
            '$selectedChildId:${list.map((child) => child.id).join(",")}',
          ),
          initialValue: list.any((child) => child.id == selectedChildId)
              ? selectedChildId
              : null,
          // Without this, the field's internal Row (selected-value text +
          // dropdown arrow) is sized to its natural (unconstrained) width
          // rather than the width it's actually given — invisible while
          // there was enough slack to fit anyway, but a real overflow at
          // narrower widths (e.g. inside a half-width card on tablet/
          // desktop, or a longer child name + age).

          decoration: InputDecoration(
            prefixIcon: Icon(
              Icons.person_outline,
              size: responsive.icon(20, tablet: 22, desktop: 24),
            ),
            hintText: list.isEmpty
                ? 'No assigned children available'
                : 'Select child',
            contentPadding: EdgeInsets.symmetric(
              horizontal: responsive.w(14, tablet: 16, desktop: 18),
              vertical: responsive.h(14, tablet: 16, desktop: 18),
            ),
          ),

          items: list.map((child) {
            return DropdownMenuItem<String>(
              value: child.id,
              child: Text(
                '${toTitleCase(child.name)} (${child.ageYears} yrs)',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: responsive.sp(14, tablet: 15, desktop: 16),
                ),
              ),
            );
          }).toList(),

          onChanged: list.isEmpty ? null : onChanged,

          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (value) =>
              value == null || !list.any((child) => child.id == value)
              ? 'Select an available child'
              : null,
        );
      },
    );
  }
}
