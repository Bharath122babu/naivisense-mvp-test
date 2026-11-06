import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/responsive.dart';
import 'app_card.dart';

/// Base pulsing or static skeleton placeholder.
///
/// Uses an opacity curve to create a subtle breathing effect that communicates
/// active background retrieval without causing layout shifts or visual fatigue.
class SkeletonBox extends StatefulWidget {
  final double? width;
  final double height;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? margin;
  final bool animate;

  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius,
    this.margin,
    this.animate = true,
  });

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _opacityAnimation;

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _controller = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1200),
      )..repeat(reverse: true);

      _opacityAnimation = Tween<double>(
        begin: 0.45,
        end: 0.95,
      ).animate(
        CurvedAnimation(
          parent: _controller!,
          curve: Curves.easeInOut,
        ),
      );
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = widget.borderRadius ?? AppRadius.borderSm;
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final box = Container(
      width: widget.width,
      height: widget.height,
      margin: widget.margin,
      decoration: BoxDecoration(
        color: const Color(0xFFE2E8F0),
        borderRadius: effectiveRadius,
      ),
    );

    if (!widget.animate || disableAnimations || _opacityAnimation == null) {
      return Opacity(opacity: 0.7, child: box);
    }

    return AnimatedBuilder(
      animation: _opacityAnimation!,
      builder: (context, child) => Opacity(
        opacity: _opacityAnimation!.value,
        child: child,
      ),
      child: box,
    );
  }
}

/// Convenience skeleton representation of a text line.
class SkeletonLine extends StatelessWidget {
  final double? width;
  final double height;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? margin;
  final bool animate;

  const SkeletonLine({
    super.key,
    this.width,
    this.height = 14,
    this.borderRadius,
    this.margin,
    this.animate = true,
  });

  @override
  Widget build(BuildContext context) {
    return SkeletonBox(
      width: width,
      height: height,
      borderRadius: borderRadius ?? AppRadius.borderXs,
      margin: margin,
      animate: animate,
    );
  }
}

/// Convenience circular skeleton element (e.g. For avatars, circular icons).
class SkeletonCircle extends StatelessWidget {
  final double size;
  final EdgeInsetsGeometry? margin;
  final bool animate;

  const SkeletonCircle({
    super.key,
    required this.size,
    this.margin,
    this.animate = true,
  });

  @override
  Widget build(BuildContext context) {
    return SkeletonBox(
      width: size,
      height: size,
      borderRadius: BorderRadius.circular(size / 2),
      margin: margin,
      animate: animate,
    );
  }
}

/// Generic card skeleton preserving standard clinical card elevation and spacing.
class CardSkeleton extends StatelessWidget {
  final double? height;
  final EdgeInsetsGeometry? padding;
  final bool showHeader;
  final bool showActions;
  final int contentLines;
  final bool animate;

  const CardSkeleton({
    super.key,
    this.height,
    this.padding,
    this.showHeader = true,
    this.showActions = false,
    this.contentLines = 3,
    this.animate = true,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      variant: AppCardVariant.outlined,
      padding: padding ?? const EdgeInsets.all(AppSpacing.md),
      child: SizedBox(
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showHeader) ...[
              Row(
                children: [
                  SkeletonCircle(size: 36, animate: animate),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonLine(width: 140, height: 16, animate: animate),
                        const SizedBox(height: AppSpacing.xxs),
                        SkeletonLine(width: 90, height: 12, animate: animate),
                      ],
                    ),
                  ),
                  SkeletonBox(
                    width: 50,
                    height: 22,
                    borderRadius: AppRadius.borderFull,
                    animate: animate,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              const Divider(height: 1, color: AppColors.divider),
              const SizedBox(height: AppSpacing.md),
            ],
            for (int i = 0; i < contentLines; i++) ...[
              SkeletonLine(
                width: i == contentLines - 1 ? 160 : double.infinity,
                height: 14,
                animate: animate,
              ),
              if (i < contentLines - 1)
                const SizedBox(height: AppSpacing.xs),
            ],
            if (showActions) ...[
              const SizedBox(height: AppSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SkeletonBox(
                    width: 70,
                    height: 32,
                    borderRadius: AppRadius.borderMd,
                    animate: animate,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  SkeletonBox(
                    width: 90,
                    height: 32,
                    borderRadius: AppRadius.borderMd,
                    animate: animate,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Skeleton representation of a Child Card in Parent or Therapist views.
class ChildCardSkeleton extends StatelessWidget {
  final bool animate;

  const ChildCardSkeleton({super.key, this.animate = true});

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return AppCard(
      variant: AppCardVariant.outlined,
      padding: EdgeInsets.all(r.w(16, tablet: 18, desktop: 20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SkeletonCircle(
                size: r.icon(48, tablet: 52, desktop: 56),
                animate: animate,
              ),
              r.gapW(12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonLine(
                      width: r.w(120, tablet: 140, desktop: 160),
                      height: r.h(16),
                      animate: animate,
                    ),
                    r.gapH(6),
                    Row(
                      children: [
                        SkeletonBox(
                          width: 44,
                          height: 18,
                          borderRadius: AppRadius.borderFull,
                          animate: animate,
                        ),
                        r.gapW(6),
                        SkeletonBox(
                          width: 60,
                          height: 18,
                          borderRadius: AppRadius.borderFull,
                          animate: animate,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              SkeletonBox(
                width: 24,
                height: 24,
                borderRadius: AppRadius.borderSm,
                animate: animate,
              ),
            ],
          ),
          r.gapH(16),
          const Divider(height: 1, color: AppColors.divider),
          r.gapH(14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SkeletonLine(width: 80, height: 12, animate: animate),
              SkeletonLine(width: 100, height: 12, animate: animate),
            ],
          ),
          r.gapH(12),
          SkeletonBox(
            width: double.infinity,
            height: 6,
            borderRadius: AppRadius.borderXs,
            animate: animate,
          ),
        ],
      ),
    );
  }
}

/// Responsive grid of ChildCard skeletons matching real dashboard layouts.
class ChildGridSkeleton extends StatelessWidget {
  final int count;
  final bool animate;

  const ChildGridSkeleton({super.key, this.count = 4, this.animate = true});

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final crossAxisCount = r.isMobile
        ? 1
        : r.isTablet
        ? 2
        : 3;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: count,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: r.w(16),
        mainAxisSpacing: r.h(16),
        childAspectRatio: r.isMobile
            ? 1.05
            : r.isTablet
            ? 0.95
            : 0.90,
      ),
      itemBuilder: (context, index) => ChildCardSkeleton(animate: animate),
    );
  }
}

/// Skeleton representation of a therapy session card.
class SessionCardSkeleton extends StatelessWidget {
  final bool animate;

  const SessionCardSkeleton({super.key, this.animate = true});

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return AppCard(
      variant: AppCardVariant.outlined,
      padding: EdgeInsets.all(r.w(14, tablet: 16, desktop: 18)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SkeletonBox(
            width: r.w(56, tablet: 62, desktop: 68),
            height: r.h(50, tablet: 54, desktop: 58),
            borderRadius: AppRadius.borderMd,
            animate: animate,
          ),
          r.gapW(14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    SkeletonLine(
                      width: r.w(110, tablet: 130, desktop: 150),
                      height: 16,
                      animate: animate,
                    ),
                    SkeletonBox(
                      width: 58,
                      height: 20,
                      borderRadius: AppRadius.borderFull,
                      animate: animate,
                    ),
                  ],
                ),
                r.gapH(8),
                Row(
                  children: [
                    SkeletonCircle(size: 16, animate: animate),
                    r.gapW(6),
                    SkeletonLine(
                      width: r.w(90, tablet: 110, desktop: 130),
                      height: 12,
                      animate: animate,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// List of session skeletons.
class SessionListSkeleton extends StatelessWidget {
  final int count;
  final bool animate;

  const SessionListSkeleton({super.key, this.count = 3, this.animate = true});

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: count,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (_, __) => SessionCardSkeleton(animate: animate),
    );
  }
}

/// Skeleton representation for clinical details (Home Plan, Diet Plan, Assessments).
class ClinicalSectionSkeleton extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool animate;

  const ClinicalSectionSkeleton({
    super.key,
    required this.title,
    required this.icon,
    this.animate = true,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return AppCard(
      variant: AppCardVariant.clinical,
      padding: EdgeInsets.all(r.w(16, tablet: 20, desktop: 24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.textSecondary, size: 20),
              r.gapW(8),
              Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              SkeletonBox(
                width: 64,
                height: 22,
                borderRadius: AppRadius.borderFull,
                animate: animate,
              ),
            ],
          ),
          r.gapH(16),
          SkeletonLine(width: 180, height: 14, animate: animate),
          r.gapH(8),
          SkeletonLine(width: double.infinity, height: 12, animate: animate),
          r.gapH(6),
          SkeletonLine(width: 220, height: 12, animate: animate),
          r.gapH(18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: AppRadius.borderMd,
              border: Border.all(color: AppColors.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonLine(width: 120, height: 14, animate: animate),
                const SizedBox(height: AppSpacing.sm),
                SkeletonLine(width: double.infinity, height: 12, animate: animate),
                const SizedBox(height: AppSpacing.xs),
                SkeletonLine(width: 190, height: 12, animate: animate),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Skeleton for tabular/roster data (e.g. Verification Queue, Payments, Staff).
class TableSkeleton extends StatelessWidget {
  final int rows;
  final bool animate;

  const TableSkeleton({super.key, this.rows = 4, this.animate = true});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      variant: AppCardVariant.outlined,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            color: AppColors.background,
            child: Row(
              children: [
                Expanded(child: SkeletonLine(height: 14, animate: animate)),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: SkeletonLine(height: 14, animate: animate)),
                const SizedBox(width: AppSpacing.md),
                SkeletonBox(
                  width: 60,
                  height: 14,
                  borderRadius: AppRadius.borderXs,
                  animate: animate,
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.divider),
          for (int i = 0; i < rows; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.md,
              ),
              child: Row(
                children: [
                  SkeletonCircle(size: 28, animate: animate),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonLine(width: 110, height: 14, animate: animate),
                        const SizedBox(height: AppSpacing.xxs),
                        SkeletonLine(width: 70, height: 11, animate: animate),
                      ],
                    ),
                  ),
                  SkeletonBox(
                    width: 72,
                    height: 24,
                    borderRadius: AppRadius.borderFull,
                    animate: animate,
                  ),
                ],
              ),
            ),
            if (i < rows - 1)
              const Divider(height: 1, color: AppColors.divider),
          ],
        ],
      ),
    );
  }
}
