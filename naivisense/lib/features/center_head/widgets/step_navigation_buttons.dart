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
    int? step,
    int? currentStep,
    this.totalSteps = 6,
    required this.loading,
    required this.onBack,
    required this.onNext,
    this.finalLabel = 'Submit',
  }) : step = (step ?? currentStep) ?? 0;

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
              child: SizedBox(
                height: r.isMobile ? r.h(42) : r.h(44),
                child: AppButton(
                  label: 'Back',
                  outlined: true,
                  onPressed: onBack,
                ),
              ),
            ),

            SizedBox(width: r.isMobile ? r.w(10) : r.w(14)),
          ],

          Expanded(
            child: SizedBox(
              height: r.isMobile ? r.h(42) : r.h(44),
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
