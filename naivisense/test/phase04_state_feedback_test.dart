import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/theme/app_tokens.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/shared/widgets/skeleton_widgets.dart';
import 'package:naivisense/shared/widgets/state_widgets.dart' as sw;

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: ThemeData(fontFamily: 'Inter'),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

void main() {
  group('Phase 04 - Skeleton Widgets', () {
    testWidgets('SkeletonBox renders with defined geometry and no animation in test mode', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SkeletonBox(
            width: 120,
            height: 24,
            animate: false,
          ),
        ),
      );

      final boxFinder = find.byType(SkeletonBox);
      expect(boxFinder, findsOneWidget);

      final size = tester.getSize(boxFinder);
      expect(size.width, 120);
      expect(size.height, 24);
    });

    testWidgets('CardSkeleton renders header, content lines, and actions', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const CardSkeleton(
            showHeader: true,
            showActions: true,
            contentLines: 3,
            animate: false,
          ),
        ),
      );

      expect(find.byType(CardSkeleton), findsOneWidget);
      expect(find.byType(SkeletonCircle), findsOneWidget);
      expect(find.byType(SkeletonLine), findsWidgets);
    });

    testWidgets('ChildGridSkeleton renders specified number of child card placeholders', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: 800,
            height: 600,
            child: ChildGridSkeleton(count: 3, animate: false),
          ),
        ),
      );

      expect(find.byType(ChildCardSkeleton), findsNWidgets(3));
    });

    testWidgets('SessionListSkeleton renders session rows', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: 400,
            height: 600,
            child: SessionListSkeleton(count: 2, animate: false),
          ),
        ),
      );

      expect(find.byType(SessionCardSkeleton), findsNWidgets(2));
    });

    testWidgets('ClinicalSectionSkeleton renders clinical section with icon', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const ClinicalSectionSkeleton(
            title: 'Diet Plan',
            icon: Icons.restaurant_menu_outlined,
            animate: false,
          ),
        ),
      );

      expect(find.text('Diet Plan'), findsOneWidget);
      expect(find.byIcon(Icons.restaurant_menu_outlined), findsOneWidget);
    });

    testWidgets('TableSkeleton renders header and specified rows', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const TableSkeleton(rows: 4, animate: false),
        ),
      );

      expect(find.byType(TableSkeleton), findsOneWidget);
      expect(find.byType(SkeletonCircle), findsNWidgets(4));
    });
  });

  group('Phase 04 - AppEmptyState Scenarios', () {
    testWidgets('AppEmptyState.noChildren renders title, description and triggers action', (tester) async {
      bool actionTriggered = false;

      await tester.pumpWidget(
        _wrap(
          sw.AppEmptyState.noChildren(
            actionLabel: 'Enroll Child',
            onAction: () => actionTriggered = true,
          ),
        ),
      );

      expect(find.text('No Children Enrolled'), findsOneWidget);
      expect(find.byIcon(Icons.child_care_outlined), findsOneWidget);
      expect(find.text('Enroll Child'), findsOneWidget);

      await tester.tap(find.text('Enroll Child'));
      await tester.pump();

      expect(actionTriggered, isTrue);
    });

    testWidgets('AppEmptyState.noSessions renders session empty state', (tester) async {
      await tester.pumpWidget(
        _wrap(
          sw.AppEmptyState.noSessions(),
        ),
      );

      expect(find.text('No Sessions Scheduled'), findsOneWidget);
      expect(find.byIcon(Icons.event_available_outlined), findsOneWidget);
    });

    testWidgets('AppEmptyState.noPlans renders care plan empty state', (tester) async {
      await tester.pumpWidget(
        _wrap(
          sw.AppEmptyState.noPlans(),
        ),
      );

      expect(find.text('No Active Care Plan'), findsOneWidget);
      expect(find.byIcon(Icons.assignment_outlined), findsOneWidget);
    });

    testWidgets('AppEmptyState.noAlerts renders all clear state with mint branding', (tester) async {
      await tester.pumpWidget(
        _wrap(
          sw.AppEmptyState.noAlerts(),
        ),
      );

      expect(find.text('All Clear'), findsOneWidget);
      expect(find.byIcon(Icons.notifications_none_outlined), findsOneWidget);
    });

    testWidgets('AppEmptyState.noPendingRequests renders queue clear state', (tester) async {
      await tester.pumpWidget(
        _wrap(
          sw.AppEmptyState.noPendingRequests(),
        ),
      );

      expect(find.text('Queue is Clear'), findsOneWidget);
      expect(find.byIcon(Icons.task_alt_outlined), findsOneWidget);
    });

    testWidgets('AppEmptyState.noClinicalHistory renders clinical history empty state', (tester) async {
      await tester.pumpWidget(
        _wrap(
          sw.AppEmptyState.noClinicalHistory(),
        ),
      );

      expect(find.text('No Clinical History'), findsOneWidget);
      expect(find.byIcon(Icons.history_edu_outlined), findsOneWidget);
    });

    testWidgets('AppEmptyState compact mode renders single row', (tester) async {
      await tester.pumpWidget(
        _wrap(
          sw.AppEmptyState.noSessions(compact: true),
        ),
      );

      expect(find.text('There are no upcoming therapy sessions scheduled for this period.'), findsOneWidget);
      expect(find.byType(Row), findsWidgets);
    });
  });

  group('Phase 04 - AppErrorState & Accessibility', () {
    testWidgets('AppErrorState includes Semantics liveRegion for screen reader announcements', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const sw.AppErrorState(
            title: 'Test Error',
            message: 'Unable to load clinical records',
            icon: Icons.error_outline,
          ),
        ),
      );

      final semanticsFinder = find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.liveRegion == true,
      );
      expect(semanticsFinder, findsOneWidget);
      expect(find.text('Unable to load clinical records'), findsOneWidget);
    });

    testWidgets('AppErrorState.fromException categorizes network issues and supports retry', (tester) async {
      bool retryClicked = false;
      const networkException = AppException(
        'Unable to connect to the server. Check your connection.',
        code: 'NETWORK_ERROR',
        retryable: true,
      );

      await tester.pumpWidget(
        _wrap(
          sw.AppErrorState.fromException(
            networkException,
            onRetry: () => retryClicked = true,
          ),
        ),
      );

      expect(find.text('Connection Interrupted'), findsOneWidget);
      expect(find.byIcon(Icons.wifi_off_outlined), findsOneWidget);
      expect(find.text('Reconnect'), findsOneWidget);

      await tester.tap(find.text('Reconnect'));
      await tester.pump();

      expect(retryClicked, isTrue);
    });

    testWidgets('AppErrorState.fromException categorizes 401 unauthorized session expiration', (tester) async {
      const authException = AppException(
        'Session expired; sign in again',
        code: 'UNAUTHORIZED',
        statusCode: 401,
      );

      await tester.pumpWidget(
        _wrap(
          sw.AppErrorState.fromException(authException),
        ),
      );

      expect(find.text('Session Expired'), findsOneWidget);
      expect(find.byIcon(Icons.lock_clock_outlined), findsOneWidget);
      expect(find.text('Sign In Again'), findsOneWidget);
    });

    testWidgets('AppOfflineBanner displays warning message and retry action', (tester) async {
      bool retryFired = false;

      await tester.pumpWidget(
        _wrap(
          sw.AppOfflineBanner(onRetry: () => retryFired = true),
        ),
      );

      expect(find.byIcon(Icons.wifi_off_rounded), findsOneWidget);
      expect(
        find.text('Working offline — recorded entries will synchronize when connected.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Retry'));
      await tester.pump();

      expect(retryFired, isTrue);
    });

    testWidgets('Legacy LoadingWidget and EmptyWidget remain 100% backward compatible', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const Column(
            children: [
              sw.LoadingWidget(message: 'Testing legacy loading'),
              sw.EmptyWidget(message: 'Testing legacy empty', icon: Icons.folder_open),
            ],
          ),
        ),
      );

      expect(find.text('Testing legacy loading'), findsOneWidget);
      expect(find.text('Testing legacy empty'), findsOneWidget);
      expect(find.byIcon(Icons.folder_open), findsOneWidget);
    });
  });
}
