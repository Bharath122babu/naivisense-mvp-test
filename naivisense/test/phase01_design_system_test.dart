import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/theme/app_theme.dart';
import 'package:naivisense/core/theme/app_tokens.dart';
import 'package:naivisense/shared/widgets/app_button.dart';
import 'package:naivisense/shared/widgets/app_card.dart';
import 'package:naivisense/shared/widgets/section_header.dart';
import 'package:naivisense/shared/widgets/app_toast.dart';

void main() {
  group('Phase 01 - Design Tokens & Theme Foundation', () {
    test('all action colors and control borders strictly meet contrast minimums', () {
      for (final color in [
        AppColors.primaryBlue,
        AppColors.success,
        AppColors.error,
        AppColors.warning,
        AppColors.textSecondary,
        AppColors.destructive,
      ]) {
        expect(
          1.05 / (color.computeLuminance() + 0.05),
          greaterThanOrEqualTo(4.5),
          reason: 'Color $color must satisfy WCAG AA 4.5:1 text contrast on light background',
        );
      }

      expect(
        1.05 / (AppColors.controlBorder.computeLuminance() + 0.05),
        greaterThanOrEqualTo(3.0),
        reason: 'Control border must satisfy 3:1 graphical component contrast',
      );
    });

    test('spacing and radius tokens strictly follow positive monotonic progression', () {
      expect(AppSpacing.xxxs, lessThan(AppSpacing.xxs));
      expect(AppSpacing.xxs, lessThan(AppSpacing.xs));
      expect(AppSpacing.xs, lessThan(AppSpacing.sm));
      expect(AppSpacing.sm, lessThan(AppSpacing.md));
      expect(AppSpacing.md, lessThan(AppSpacing.lg));
      expect(AppSpacing.lg, lessThan(AppSpacing.xl));
      expect(AppSpacing.xl, lessThan(AppSpacing.xxl));

      expect(AppRadius.xs, lessThan(AppRadius.sm));
      expect(AppRadius.sm, lessThan(AppRadius.md));
      expect(AppRadius.md, lessThan(AppRadius.lg));
      expect(AppRadius.lg, lessThan(AppRadius.xl));
      expect(AppRadius.xl, lessThan(AppRadius.full));
    });

    testWidgets('AppTheme.light supplies compliant typography and component themes', (tester) async {
      final theme = AppTheme.light;
      expect(theme.useMaterial3, isTrue);
      expect(theme.cardTheme.elevation, 0);
      expect(theme.cardTheme.color, AppColors.surface);
      expect(theme.elevatedButtonTheme.style?.minimumSize?.resolve({}), const Size(48, 48));
      expect(theme.outlinedButtonTheme.style?.minimumSize?.resolve({}), const Size(48, 48));
    });
  });

  group('Phase 01 - AppButton Variants & Behavior', () {
    testWidgets('primary, mint, and destructive button variants render with proper styling', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Column(
              children: [
                AppButton(label: 'Primary Action', onPressed: () {}),
                AppButton.mint(label: 'Mint Confirm', onPressed: () {}),
                AppButton.destructive(label: 'Delete Record', onPressed: () {}),
                const AppButton(label: 'Outlined Action', outlined: true),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Primary Action'), findsOneWidget);
      expect(find.text('Mint Confirm'), findsOneWidget);
      expect(find.text('Delete Record'), findsOneWidget);
      expect(find.text('Outlined Action'), findsOneWidget);
    });

    testWidgets('button retains label and displays progress spinner during loading', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: AppButton(
              label: 'Saving Assessment',
              loading: true,
              outlined: false,
            ),
          ),
        ),
      );

      expect(find.text('Saving Assessment'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      expect(button.onPressed, isNull, reason: 'Button must be disabled while loading');
    });
  });

  group('Phase 01 - AppCard Variants', () {
    testWidgets('AppCard renders outlined, elevated, filled, and clinical variants', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  const AppCard(
                    variant: AppCardVariant.outlined,
                    child: Text('Outlined Card'),
                  ),
                  const AppCard(
                    variant: AppCardVariant.elevated,
                    child: Text('Elevated Card'),
                  ),
                  const AppCard(
                    variant: AppCardVariant.filled,
                    child: Text('Filled Card'),
                  ),
                  const AppCard(
                    variant: AppCardVariant.clinical,
                    accentColor: AppColors.mintGreen,
                    child: Text('Clinical Plan Card'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Outlined Card'), findsOneWidget);
      expect(find.text('Elevated Card'), findsOneWidget);
      expect(find.text('Filled Card'), findsOneWidget);
      expect(find.text('Clinical Plan Card'), findsOneWidget);
    });
  });

  group('Phase 01 - AppSectionHeader & AppToast', () {
    testWidgets('AppSectionHeader renders title, subtitle, icon, badge, and action', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: AppSectionHeader(
              title: 'Clinical Progress',
              subtitle: 'Last updated 2 hours ago',
              icon: Icons.show_chart,
              badgeText: 'Active',
              badgeColor: AppColors.mintGreen,
              action: TextButton(onPressed: () {}, child: const Text('View history')),
            ),
          ),
        ),
      );

      expect(find.text('Clinical Progress'), findsOneWidget);
      expect(find.text('Last updated 2 hours ago'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('View history'), findsOneWidget);
      expect(find.byIcon(Icons.show_chart), findsOneWidget);
    });

    test('AppToastType supports error, success, and info variants', () {
      expect(AppToastType.values, contains(AppToastType.error));
      expect(AppToastType.values, contains(AppToastType.success));
      expect(AppToastType.values, contains(AppToastType.info));
    });
  });
}
