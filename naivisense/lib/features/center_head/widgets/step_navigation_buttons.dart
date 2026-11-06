import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/shared/widgets/app_button.dart';

class StepNavigationButtons extends StatelessWidget {
  final int step;
  final int totalSteps;
  final bool loading;
  final VoidCallback onBack;
  final VoidCallback onNext;
  final String finalLabel;

  const StepNavigationButtons({
    super.key,
    required this.step,
    required this.totalSteps,
    required this.loading,
    required this.onBack,
    required this.onNext,
    this.finalLabel = 'Enroll Therapist',
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Container(
      color: AppColors.surface,
      padding: EdgeInsets.only(
        top: r.h(10),
        bottom: r.isMobile ? r.h(14) : r.h(16),
      ),
      child: Row(
        children: [
          if (step > 0) ...[
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: AppButton(
                  label: 'Back',
                  outlined: true,
                  onPressed: loading ? null : onBack,
                ),
              ),
            ),

            SizedBox(width: r.isMobile ? r.w(10) : r.w(14)),
          ],

          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: AppButton(
                label: step == totalSteps - 1 ? finalLabel : 'Next',
                loading: loading,
                onPressed: onNext,
                icon: step == totalSteps - 1
                    ? Icons.check
                    : Icons.arrow_forward,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
