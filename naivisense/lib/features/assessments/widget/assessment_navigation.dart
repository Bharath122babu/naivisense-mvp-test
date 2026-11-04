import 'package:flutter/material.dart';
import '../../../shared/widgets/app_button.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';

class AssessmentNavigation extends StatelessWidget {
  final bool loading;
  final int currentPage;
  final int totalPages;
  final VoidCallback? onNext;
  final VoidCallback? onPrevious;
  final VoidCallback? onSubmit;

  const AssessmentNavigation({
    super.key,
    required this.loading,
    required this.currentPage,
    required this.totalPages,
    this.onNext,
    this.onPrevious,
    this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final isLast = currentPage == totalPages - 1;
    final textScale = MediaQuery.textScalerOf(context).scale(1);

    final counterSize = (r.sp(12, tablet: 13, desktop: 14) * textScale).clamp(
      11.0,
      16.0,
    );

    final navContent = LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 360;

        if (compact) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${currentPage + 1} / $totalPages',
                style: TextStyle(
                  fontSize: counterSize,
                  color: AppColors.textSecondary,
                ),
              ),

              r.gapH(8),

              Row(
                children: [
                  Expanded(
                    child: Opacity(
                      opacity: currentPage > 0 ? 1 : 0,
                      child: _NavButton(
                        label: 'Back',
                        icon: Icons.arrow_back,
                        outlined: true,
                        onTap: (!loading && currentPage > 0)
                            ? onPrevious
                            : null,
                      ),
                    ),
                  ),

                  r.gapW(10),

                  Expanded(
                    child: _NavButton(
                      label: isLast ? 'Submit' : 'Next',
                      icon: isLast
                          ? (loading ? Icons.hourglass_top : Icons.check)
                          : Icons.arrow_forward,
                      outlined: false,
                      onTap: loading ? null : (isLast ? onSubmit : onNext),
                    ),
                  ),
                ],
              ),
            ],
          );
        }

        return Row(
          children: [
            Opacity(
              opacity: currentPage > 0 ? 1 : 0,
              child: _NavButton(
                label: 'Back',
                icon: Icons.arrow_back,
                outlined: true,
                onTap: (!loading && currentPage > 0) ? onPrevious : null,
              ),
            ),

            const Spacer(),

            Text(
              '${currentPage + 1} / $totalPages',
              style: TextStyle(
                fontSize: counterSize,
                color: AppColors.textSecondary,
              ),
            ),

            const Spacer(),

            _NavButton(
              label: isLast ? 'Submit' : 'Next',
              icon: isLast
                  ? (loading ? Icons.hourglass_top : Icons.check)
                  : Icons.arrow_forward,
              outlined: false,
              onTap: loading ? null : (isLast ? onSubmit : onNext),
            ),
          ],
        );
      },
    );

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: r.horizontalPadding,
          vertical: r.verticalPadding,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: r.assessmentContentMaxWidth),
            child: navContent,
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool outlined;
  final VoidCallback? onTap;

  const _NavButton({
    required this.label,
    required this.icon,
    required this.outlined,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) =>
      AppButton(label: label, icon: icon, outlined: outlined, onPressed: onTap);
}
