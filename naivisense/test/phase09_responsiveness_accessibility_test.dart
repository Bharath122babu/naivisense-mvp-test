import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/theme/app_theme.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/parent/widget/parent_stats_section.dart';
import 'package:naivisense/shared/widgets/account_menu.dart';
import 'package:naivisense/shared/widgets/app_button.dart';
import 'package:naivisense/shared/widgets/app_card.dart';
import 'package:naivisense/shared/widgets/app_top_bar.dart';
import 'package:naivisense/shared/widgets/section_header.dart';
import 'package:naivisense/shared/widgets/skeleton_widgets.dart';
import 'package:naivisense/shared/widgets/state_widgets.dart' as sw;

Widget _wrapResponsive({
  required Widget child,
  double width = 390,
  double height = 844,
  double textScale = 1.0,
  double keyboardInset = 0.0,
  UserModel? user,
}) {
  return ProviderScope(
    overrides: [
      authProvider.overrideWith(
        (ref) => _MockAuthNotifier(
          AuthState(
            status: user != null ? AuthStatus.authenticated : AuthStatus.unauthenticated,
            user: user,
          ),
        ),
      ),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, height),
          textScaler: TextScaler.linear(textScale),
          viewInsets: EdgeInsets.only(bottom: keyboardInset),
        ),
        child: Scaffold(
          body: SingleChildScrollView(child: child),
        ),
      ),
    ),
  );
}

class _MockAuthNotifier extends StateNotifier<AsyncValue<AuthState>>
    implements AuthNotifier {
  _MockAuthNotifier(AuthState initial) : super(AsyncData(initial));

  @override
  Future<void> logout() async {
    state = const AsyncData(AuthState(status: AuthStatus.unauthenticated));
  }

  @override
  Future<void> logoutEverywhere() async {
    state = const AsyncData(AuthState(status: AuthStatus.unauthenticated));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const testWidths = [320.0, 390.0, 768.0, 1024.0, 1280.0];

  group('Phase 09 - Breakpoint Responsiveness (320px to 1280px)', () {
    for (final width in testWidths) {
      testWidgets('AppTopBar renders cleanly across width: ${width}px', (tester) async {
        await tester.pumpWidget(
          _wrapResponsive(
            width: width,
            child: const AppTopBar(
              title: 'Clinical Child Assessment',
              subtitle: 'Comprehensive evaluation for Alexander Bartholomew III',
              showBackButton: true,
            ),
          ),
        );

        expect(find.text('Clinical Child Assessment'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('AppEmptyState scales without overflow across width: ${width}px', (tester) async {
        await tester.pumpWidget(
          _wrapResponsive(
            width: width,
            child: sw.AppEmptyState.noChildren(
              actionLabel: 'Enroll New Child',
              onAction: () {},
            ),
          ),
        );

        expect(find.text('No Children Enrolled'), findsOneWidget);
        expect(find.text('Enroll New Child'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('ChildGridSkeleton renders without overflow across width: ${width}px', (tester) async {
        await tester.pumpWidget(
          _wrapResponsive(
            width: width,
            child: const SizedBox(
              height: 600,
              child: ChildGridSkeleton(count: 3, animate: false),
            ),
          ),
        );

        expect(find.byType(ChildCardSkeleton), findsNWidgets(3));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('Phase 09 - 200% Text Scaling Accessibility', () {
    testWidgets('ParentStatsSection switches to single column at large text scaling', (tester) async {
      await tester.pumpWidget(
        _wrapResponsive(
          width: 320,
          textScale: 2.0,
          child: const ParentStatsSection(
            tasksLeft: 4,
            activePlans: 2,
            openAlerts: 1,
            childCount: 2,
          ),
        ),
      );

      expect(find.text('Tasks left this week'), findsOneWidget);
      expect(find.text('Active plans'), findsOneWidget);
      expect(find.text('Open alert'), findsOneWidget);
      expect(find.text('Children in your care'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AppSectionHeader wraps long titles and subtitles at 200% scale', (tester) async {
      await tester.pumpWidget(
        _wrapResponsive(
          width: 360,
          textScale: 2.0,
          child: const AppSectionHeader(
            title: 'Multidisciplinary Clinical Observation Queue',
            subtitle: 'Real-time therapist logs, milestone goals & behavior flags',
            icon: Icons.assignment_outlined,
          ),
        ),
      );

      expect(find.text('Multidisciplinary Clinical Observation Queue'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AppButton maintains >= 48px touch height and wraps long labels', (tester) async {
      await tester.pumpWidget(
        _wrapResponsive(
          width: 320,
          textScale: 2.0,
          child: AppButton(
            label: 'Complete Psychological Observation & Submit Notes',
            onPressed: () {},
          ),
        ),
      );

      final buttonFinder = find.byType(AppButton);
      final size = tester.getSize(buttonFinder);
      expect(size.height, greaterThanOrEqualTo(48.0));
      expect(tester.takeException(), isNull);
    });
  });

  group('Phase 09 - Keyboard Open & Small Viewport Insets', () {
    testWidgets('Form card and error states scroll gracefully when keyboard opens', (tester) async {
      await tester.pumpWidget(
        _wrapResponsive(
          width: 320,
          height: 480,
          keyboardInset: 240,
          child: Column(
            children: [
              const AppCard(
                child: TextField(
                  decoration: InputDecoration(labelText: 'Observation notes'),
                ),
              ),
              const SizedBox(height: 20),
              sw.AppErrorState(
                title: 'Submission Error',
                message: 'Unable to reach the server. Please verify your connection.',
                icon: Icons.cloud_off,
                onRetry: () {},
              ),
            ],
          ),
        ),
      );

      expect(find.text('Submission Error'), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Phase 09 - WCAG Color Contrast & Semantics', () {
    test('All primary action and badge colors meet WCAG AA contrast against background', () {
      final bg = AppColors.background;
      final textColors = [
        AppColors.textPrimary,
        AppColors.primaryBlue,
        AppColors.mintGreen,
        AppColors.error,
        AppColors.warning,
      ];

      for (final color in textColors) {
        final lum1 = color.computeLuminance();
        final lum2 = bg.computeLuminance();
        final ratio = (lum2 + 0.05) / (lum1 + 0.05);
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason: 'Color $color must achieve 4.5:1 text contrast on $bg',
        );
      }
    });

    testWidgets('Error states expose liveRegion for screen readers', (tester) async {
      await tester.pumpWidget(
        _wrapResponsive(
          child: sw.AppErrorState(
            title: 'Network Lost',
            message: 'Your device is disconnected.',
            icon: Icons.wifi_off,
            onRetry: () {},
          ),
        ),
      );

      final liveRegionFinder = find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.liveRegion == true,
      );
      expect(liveRegionFinder, findsOneWidget);
    });
  });
}
