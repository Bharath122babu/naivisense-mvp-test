import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Wraps an enrollment wizard's `Form` in a locally-scoped, more compact
/// `InputDecorationTheme` + a smaller ambient `IconTheme`. The app-wide
/// theme (`app_theme.dart`) stays untouched — its 16/14 content padding
/// and default 24px icon size are relied on everywhere else in the app
/// — so this only affects `TextFormField`s that live under this
/// wrapper: the bare `InputDecoration(labelText:, prefixIcon: Icon(...))`
/// fields used by the Therapist, Child, and Parent enrollment screens
/// (none sets its own content padding or icon size, so all three inherit
/// from here) — Parent used to set every decoration property explicitly
/// via a since-removed `CompactEnrollmentField`, before its layout was
/// brought in line with Therapist/Child's shared pattern.
class CompactEnrollmentFieldTheme extends StatelessWidget {
  final Widget child;

  const CompactEnrollmentFieldTheme({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);

    return Theme(
      data: base.copyWith(
        iconTheme: base.iconTheme.copyWith(size: 18),
        inputDecorationTheme: base.inputDecorationTheme.copyWith(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 13,
            vertical: 14,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.controlBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.controlBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(
              color: AppColors.primaryBlue,
              width: 1.5,
            ),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.softCoral),
          ),
        ),
      ),
      child: child,
    );
  }
}
