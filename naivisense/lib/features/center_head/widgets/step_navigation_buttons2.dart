import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/shared/widgets/app_button.dart';

class StepNavigationButtons extends StatelessWidget {
  final int currentStep;
  final bool loading;
  final VoidCallback onBack;
  final VoidCallback onNext;
  final String finalLabel;

  const StepNavigationButtons({
    super.key,
    required this.currentStep,
    required this.loading,
    required this.onBack,
    required this.onNext,
    this.finalLabel = 'Submit Enrollment',
  });

  @override
  Widget build(BuildContext context) {
    final ui = Responsive(context);

    return Container(
      color: AppColors.surface,
      padding: EdgeInsets.fromLTRB(ui.sw(16), ui.sh(8), ui.sw(16), ui.sh(16)),
      child: Row(
        children: [
          if (currentStep > 0)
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

          if (currentStep > 0) SizedBox(width: ui.sw(10)),

          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: AppButton(
                label: currentStep == 5 ? finalLabel : 'Next',
                loading: loading,
                onPressed: onNext,
                icon: currentStep == 5 ? Icons.check : Icons.arrow_forward,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
