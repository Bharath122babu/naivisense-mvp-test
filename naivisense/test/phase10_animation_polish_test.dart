import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/theme/app_theme.dart';
import 'package:naivisense/core/theme/app_tokens.dart';
import 'package:naivisense/core/theme/page_transitions.dart';
import 'package:naivisense/shared/widgets/app_button.dart';
import 'package:naivisense/shared/widgets/app_card.dart';
import 'package:naivisense/shared/widgets/app_expandable.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 10: Animation & Motion Polish Tests', () {
    testWidgets('AppTheme integrates NaiviPageTransitionsBuilder and clinical themes',
        (tester) async {
      final theme = AppTheme.light;

      expect(theme.pageTransitionsTheme, isNotNull);
      final androidBuilder = theme.pageTransitionsTheme.builders[TargetPlatform.android];
      expect(androidBuilder, isA<NaiviPageTransitionsBuilder>());

      expect(theme.dialogTheme.backgroundColor, equals(AppColors.surface));
      expect(theme.tabBarTheme.indicatorColor, equals(AppColors.primaryBlue));
      expect(theme.expansionTileTheme.iconColor, equals(AppColors.primaryBlue));
    });

    testWidgets('NaiviPageTransitionsBuilder bypasses animation when reduce-motion is active',
        (tester) async {
      const builder = NaiviPageTransitionsBuilder();
      late BuildContext capturedContext;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                capturedContext = context;
                return const Scaffold(body: Text('Home'));
              },
            ),
          ),
        ),
      );

      final route = MaterialPageRoute<void>(builder: (_) => const Text('Next'));
      final animation = AnimationController(vsync: const TestVSync());

      final result = builder.buildTransitions<void>(
        route,
        capturedContext,
        animation,
        animation,
        const Text('Target'),
      );

      // When animations disabled, returns the child directly without Slide or Fade
      expect(result, isA<Text>());
      animation.dispose();
    });

    testWidgets('AppButton uses AnimatedSwitcher for state transitions',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: AppButton(
              label: 'Submit Action',
              loading: false,
              onPressed: () {},
            ),
          ),
        ),
      );

      expect(find.byType(AnimatedSwitcher), findsOneWidget);
      expect(find.text('Submit Action'), findsOneWidget);
    });

    testWidgets('AppCard provides interactive hover feedback when onTap is provided',
        (tester) async {
      bool tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: AppCard(
              onTap: () => tapped = true,
              child: const Text('Interactive Card'),
            ),
          ),
        ),
      );

      expect(find.byType(MouseRegion), findsOneWidget);
      expect(find.byType(AnimatedContainer), findsOneWidget);

      await tester.tap(find.text('Interactive Card'));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
    });

    testWidgets('AppCard without onTap remains lightweight with no MouseRegion',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: AppCard(
              child: Text('Static Card'),
            ),
          ),
        ),
      );

      expect(find.byType(MouseRegion), findsNothing);
      expect(find.text('Static Card'), findsOneWidget);
    });

    testWidgets('AppExpandable opens smoothly on tap and notifies callback',
        (tester) async {
      bool expandedState = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: AppExpandable(
                title: const Text('Clinical History'),
                subtitle: const Text('3 recorded observations'),
                onExpansionChanged: (val) => expandedState = val,
                child: const Text('Detailed Medical Notes'),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Clinical History'), findsOneWidget);
      expect(find.text('3 recorded observations'), findsOneWidget);
      expect(expandedState, isFalse);

      // Tap header to expand
      await tester.tap(find.text('Clinical History'));
      await tester.pumpAndSettle();

      expect(expandedState, isTrue);
      expect(find.text('Detailed Medical Notes'), findsOneWidget);

      // Tap header to collapse
      await tester.tap(find.text('Clinical History'));
      await tester.pumpAndSettle();

      expect(expandedState, isFalse);
    });
  });
}
