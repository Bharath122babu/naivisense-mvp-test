import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import 'score_bar.dart';

class ScoreAveragesCard extends StatelessWidget {
  final List<double?> attention;
  final List<double?> communication;
  final List<double?> motor;
  final List<double?> behavior;

  const ScoreAveragesCard({
    super.key,
    required this.attention,
    required this.communication,
    required this.motor,
    required this.behavior,
  });

  double? _average(List<double?> values) {
    final measured = values.whereType<double>().toList();
    if (measured.isEmpty) return null;
    return measured.reduce((a, b) => a + b) / measured.length;
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Container(
      padding: r.allPadding(13, tablet: 15, desktop: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(14, tablet: 16, desktop: 16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Average Scores',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              fontSize: r.sp(15, tablet: 16, desktop: 17),
            ),
          ),

          r.gapH(12, tablet: 13, desktop: 14),

          ScoreBar(
            label: 'Attention',
            value: _average(attention),
            color: AppColors.primaryBlue,
          ),

          r.gapH(8, tablet: 10, desktop: 12),

          ScoreBar(
            label: 'Communication',
            value: _average(communication),
            color: AppColors.mintGreen,
          ),

          r.gapH(8, tablet: 10, desktop: 12),

          ScoreBar(
            label: 'Motor Skills',
            value: _average(motor),
            color: AppColors.warmYellow,
          ),

          r.gapH(8, tablet: 10, desktop: 12),

          ScoreBar(
            label: 'Behavior',
            value: _average(behavior),
            color: AppColors.softCoral,
          ),
        ],
      ),
    );
  }
}
