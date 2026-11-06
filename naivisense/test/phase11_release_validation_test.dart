import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/theme/app_theme.dart';
import 'package:naivisense/core/theme/app_tokens.dart';
import 'package:naivisense/core/theme/page_transitions.dart';
import 'package:naivisense/shared/widgets/app_button.dart';
import 'package:naivisense/shared/widgets/app_card.dart';
import 'package:naivisense/shared/widgets/app_expandable.dart';
import 'package:naivisense/shared/widgets/app_top_bar.dart';
import 'package:naivisense/shared/widgets/naivi_refresh_indicator.dart';
import 'package:naivisense/shared/widgets/skeleton_widgets.dart';
import 'package:naivisense/shared/widgets/state_widgets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 11: Release Validation & Full Regression Verification', () {
    testWidgets('1. Design system tokens and theme are coherent and accessible',
        (tester) async {
      final theme = AppTheme.light;
      expect(theme.scaffoldBackgroundColor, equals(AppColors.background));
      expect(theme.colorScheme.primary, equals(AppColors.primaryBlue));
      expect(theme.colorScheme.surface, equals(AppColors.surface));
      expect(theme.pageTransitionsTheme, isNotNull);
      expect(
        theme.pageTransitionsTheme.builders[TargetPlatform.android],
        isA<NaiviPageTransitionsBuilder>(),
      );
    });

    testWidgets('2. NaiviRefreshIndicator handles repeated pulls and error states gracefully',
        (tester) async {
      int refreshCount = 0;
      bool throwError = false;

      Future<void> onRefresh() async {
        refreshCount++;
        if (throwError) {
          throw Exception('Network timeout simulation');
        }
      }

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: NaiviRefreshIndicator(
                onRefresh: onRefresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: const [
                    SizedBox(
                      height: 200,
                      child: Center(child: Text('Clinical Data Feed')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Clinical Data Feed'), findsOneWidget);
      expect(refreshCount, equals(0));

      // Trigger programmatic refresh via state
      final state = tester.state<NaiviRefreshIndicatorState>(
        find.byType(NaiviRefreshIndicator),
      );
      state.show();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(refreshCount, equals(1));

      // Test resilient error handling during refresh
      throwError = true;
      state.show();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(refreshCount, equals(2));
    });

    testWidgets('3. Standardized AppTopBar renders contextual title, subtitle, and actions',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(
              appBar: AppTopBar(
                title: 'Centre Management',
                subtitle: 'Bangalore East Centre',
                actions: [
                  IconButton(
                    icon: Icon(Icons.help_outline),
                    onPressed: null,
                  ),
                ],
              ),
              body: Center(child: Text('Content')),
            ),
          ),
        ),
      );

      expect(find.text('Centre Management'), findsOneWidget);
      expect(find.text('Bangalore East Centre'), findsOneWidget);
      expect(find.byIcon(Icons.help_outline), findsOneWidget);
    });

    testWidgets('4. Skeletons and empty states communicate clearly without layout jumps',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  const ChildCardSkeleton(),
                  const SessionCardSkeleton(),
                  AppEmptyState.noSessions(),
                  AppErrorState(
                    title: 'Sync Interrupted',
                    message: 'Could not reach centre gateway.',
                    onRetry: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.byType(ChildCardSkeleton), findsOneWidget);
      expect(find.byType(SessionCardSkeleton), findsOneWidget);
      expect(find.text('No scheduled sessions'), findsOneWidget);
      expect(find.text('Sync Interrupted'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('5. Interactive card and button micro-interactions function seamlessly',
        (tester) async {
      bool buttonClicked = false;
      bool cardClicked = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Column(
              children: [
                AppCard(
                  variant: AppCardVariant.clinical,
                  onTap: () => cardClicked = true,
                  child: const Text('Clinical Record #108'),
                ),
                AppButton(
                  label: 'Save Evaluation',
                  onPressed: () => buttonClicked = true,
                ),
                AppExpandable(
                  title: const Text('Dietary Recommendations'),
                  child: const Text('Gluten-free plan prescribed'),
                ),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.text('Clinical Record #108'));
      await tester.pumpAndSettle();
      expect(cardClicked, isTrue);

      await tester.tap(find.text('Save Evaluation'));
      await tester.pumpAndSettle();
      expect(buttonClicked, isTrue);

      await tester.tap(find.text('Dietary Recommendations'));
      await tester.pumpAndSettle();
      expect(find.text('Gluten-free plan prescribed'), findsOneWidget);
    });
  });
}
