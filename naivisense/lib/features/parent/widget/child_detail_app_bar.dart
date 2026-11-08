import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/core/utils/string_utils.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/features/assessments/providers/assessment_provider.dart';

class ChildDetailAppBar extends ConsumerWidget {
  final ChildModel child;

  const ChildDetailAppBar({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);

    final (severityLabel, severityColor) = switch (child.severity) {
      'mild' => ('Mild', AppColors.mintGreen),
      'moderate' => ('Moderate', AppColors.warmYellow),
      'severe' => ('Severe', AppColors.softCoral),
      _ => ('Unknown', Colors.grey),
    };

    return SliverAppBar(
      pinned: true,
      stretch: true,
      elevation: 0,
      backgroundColor: AppColors.parentGradient.colors.last,

      expandedHeight: r.isDesktop
          ? 200
          : r.isTablet
          ? 150
          : 100,

      leading: const BackButton(color: Colors.white),

      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.pin,

        background: Stack(
          clipBehavior: Clip.none,
          children: [
            /// Gradient background
            Container(
              decoration: BoxDecoration(gradient: AppColors.parentGradient),
            ),

            /// Decorative circles
            Positioned(
              top: -60,
              right: -40,
              child: Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.05),
                ),
              ),
            ),

            Positioned(
              left: -50,
              bottom: 40,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.05),
                ),
              ),
            ),

            /// Floating profile card
            Positioned(
              left: r.horizontalPadding,
              right: r.horizontalPadding,
              bottom: 20,
              child: Material(
                elevation: 10,
                borderRadius: BorderRadius.circular(24),
                color: Colors.white,
                child: Padding(
                  padding: EdgeInsets.all(r.w(18)),
                  child: Row(
                    children: [
                      Hero(
                        tag: child.id,
                        child: CircleAvatar(
                          radius: r.avatar(34, tablet: 42, desktop: 48),
                          backgroundColor: AppColors.primaryBlue.withValues(
                            alpha: .15,
                          ),
                          child: Text(
                            child.name[0].toUpperCase(),
                            style: TextStyle(
                              color: AppColors.primaryBlue,
                              fontSize: r.sp(24, tablet: 28, desktop: 32),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),

                      r.gapW(18),

                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              toTitleCase(child.name),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: r.sp(20, tablet: 22, desktop: 24),
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),

                            r.gapH(8),

                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Icon(
                                  Icons.cake_outlined,
                                  size: r.icon(16),
                                  color: AppColors.textSecondary,
                                ),

                                r.gapW(6),

                                Text(
                                  "${child.ageYears} years",
                                  style: TextStyle(
                                    fontSize: r.sp(13),
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),

                            r.gapH(10),

                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: r.w(12),
                                    vertical: r.h(5),
                                  ),
                                  decoration: BoxDecoration(
                                    color: severityColor.withValues(alpha: .15),
                                    borderRadius: BorderRadius.circular(30),
                                  ),
                                  child: Text(
                                    severityLabel,
                                    style: TextStyle(
                                      color: severityColor,
                                      fontWeight: FontWeight.bold,
                                      fontSize: r.sp(12),
                                    ),
                                  ),
                                ),

                                ...(() {
                                  final assessments = ref.watch(childAssessmentsProvider(child.id)).valueOrNull ?? const [];
                                  final completedWithDq = assessments.where((a) => a.isComplete && a.developmentalQuotient > 0).toList()
                                    ..sort((a, b) => a.date.compareTo(b.date));
                                  if (completedWithDq.length >= 2) {
                                    final baseline = completedWithDq.first;
                                    final latest = completedWithDq.last;
                                    final delta = (latest.developmentalQuotient - baseline.developmentalQuotient).round();
                                    final sign = delta >= 0 ? '+$delta' : '$delta';
                                    return [
                                      Container(
                                        padding: EdgeInsets.symmetric(horizontal: r.w(12), vertical: r.h(5)),
                                        decoration: BoxDecoration(color: AppColors.emerald.withValues(alpha: .15), borderRadius: BorderRadius.circular(30)),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(delta >= 0 ? Icons.trending_up : Icons.trending_down, size: r.icon(14), color: AppColors.emerald),
                                            r.gapW(4),
                                            Text(
                                              'DQ ${baseline.developmentalQuotient.round()} -> ${latest.developmentalQuotient.round()} ($sign)',
                                              style: TextStyle(color: AppColors.emerald, fontWeight: FontWeight.bold, fontSize: r.sp(12)),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ];
                                  } else if (completedWithDq.length == 1) {
                                    final single = completedWithDq.first;
                                    return [
                                      Container(
                                        padding: EdgeInsets.symmetric(horizontal: r.w(12), vertical: r.h(5)),
                                        decoration: BoxDecoration(color: AppColors.emerald.withValues(alpha: .15), borderRadius: BorderRadius.circular(30)),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.verified_outlined, size: r.icon(14), color: AppColors.emerald),
                                            r.gapW(4),
                                            Text(
                                              'DQ ${single.developmentalQuotient.round()}',
                                              style: TextStyle(color: AppColors.emerald, fontWeight: FontWeight.bold, fontSize: r.sp(12)),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ];
                                  }
                                  return <Widget>[];
                                })(),

                                ...(() {
                                  final caregiver = child.homeContext?['primary_caregiver']?.toString();
                                  final involvement = child.homeContext?['parent_involvement']?.toString();
                                  final badges = <Widget>[];
                                  if (caregiver != null && caregiver.trim().isNotEmpty) {
                                    badges.add(
                                      Container(
                                        padding: EdgeInsets.symmetric(horizontal: r.w(12), vertical: r.h(5)),
                                        decoration: BoxDecoration(color: AppColors.warmAmber.withValues(alpha: .15), borderRadius: BorderRadius.circular(30)),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.home_outlined, size: r.icon(14), color: AppColors.warmAmber),
                                            r.gapW(4),
                                            Text('Caregiver: $caregiver', style: TextStyle(color: AppColors.warmAmber, fontWeight: FontWeight.bold, fontSize: r.sp(12))),
                                          ],
                                        ),
                                      ),
                                    );
                                  }
                                  if (involvement != null && involvement.trim().isNotEmpty) {
                                    badges.add(
                                      Container(
                                        padding: EdgeInsets.symmetric(horizontal: r.w(12), vertical: r.h(5)),
                                        decoration: BoxDecoration(color: AppColors.warmAmberSubtle, borderRadius: BorderRadius.circular(30), border: Border.all(color: AppColors.warmAmber.withValues(alpha: .3))),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.family_restroom_outlined, size: r.icon(14), color: AppColors.warmAmber),
                                            r.gapW(4),
                                            Text('Involvement: ${toTitleCase(involvement)}', style: TextStyle(color: AppColors.warmAmber, fontWeight: FontWeight.bold, fontSize: r.sp(12))),
                                          ],
                                        ),
                                      ),
                                    );
                                  }
                                  return badges;
                                })(),

                                ...child.diagnosis.map(
                                  (diagnosis) => Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: r.w(12),
                                      vertical: r.h(5),
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryBlue.withValues(
                                        alpha: .10,
                                      ),
                                      borderRadius: BorderRadius.circular(30),
                                    ),
                                    child: Text(
                                      diagnosis,
                                      style: TextStyle(
                                        color: AppColors.primaryBlue,
                                        fontWeight: FontWeight.w600,
                                        fontSize: r.sp(12),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
