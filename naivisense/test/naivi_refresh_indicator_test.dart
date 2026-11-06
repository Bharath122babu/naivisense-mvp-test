import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/shared/widgets/naivi_refresh_indicator.dart';

void main() {
  group('Phase 02 - NaiviRefreshIndicator Tests', () {
    testWidgets('renders child content in idle state without visual clutter', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NaiviRefreshIndicator(
              onRefresh: () async {},
              child: ListView(
                children: const [
                  ListTile(title: Text('Session 1')),
                  ListTile(title: Text('Session 2')),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Session 1'), findsOneWidget);
      expect(find.text('Session 2'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('programmatic show() initiates real refresh and awaits callback', (tester) async {
      final key = GlobalKey<NaiviRefreshIndicatorState>();
      final completer = Completer<void>();
      var refreshCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NaiviRefreshIndicator(
              key: key,
              onRefresh: () async {
                refreshCalled = true;
                await completer.future;
              },
              child: ListView(
                children: const [
                  ListTile(title: Text('Child Record')),
                ],
              ),
            ),
          ),
        ),
      );

      expect(refreshCalled, isFalse);

      // Trigger programmatic refresh
      key.currentState?.show();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(refreshCalled, isTrue);
      expect(key.currentState?.isRefreshing, isTrue);
      expect(key.currentState?.state, NaiviRefreshState.loading);

      // Complete the future
      completer.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(key.currentState?.isRefreshing, isFalse);
      expect(key.currentState?.state, NaiviRefreshState.idle);
    });

    testWidgets('handles onRefresh failure gracefully without throwing unhandled exceptions', (tester) async {
      final key = GlobalKey<NaiviRefreshIndicatorState>();
      final completer = Completer<void>();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NaiviRefreshIndicator(
              key: key,
              onRefresh: () async {
                await completer.future;
                throw Exception('Network connection timed out');
              },
              child: ListView(
                children: const [
                  ListTile(title: Text('Offline Content')),
                ],
              ),
            ),
          ),
        ),
      );

      key.currentState?.show();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(key.currentState?.isRefreshing, isTrue);

      // Complete with error
      completer.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull, reason: 'Refresh indicator should catch and handle failure gracefully');
      expect(key.currentState?.isRefreshing, isFalse);
      expect(key.currentState?.state, NaiviRefreshState.idle);
    });

    testWidgets('respects enabled=false and does not refresh when disabled', (tester) async {
      final key = GlobalKey<NaiviRefreshIndicatorState>();
      var refreshCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NaiviRefreshIndicator(
              key: key,
              enabled: false,
              onRefresh: () async {
                refreshCalled = true;
              },
              child: ListView(
                children: const [
                  ListTile(title: Text('Locked List')),
                ],
              ),
            ),
          ),
        ),
      );

      key.currentState?.show();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(refreshCalled, isFalse);
      expect(key.currentState?.isRefreshing, isFalse);
    });

    testWidgets('supports nested scroll views and custom displacement', (tester) async {
      final key = GlobalKey<NaiviRefreshIndicatorState>();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NaiviRefreshIndicator(
              key: key,
              displacement: 60.0,
              edgeOffset: 12.0,
              color: AppColors.primaryBlue,
              accentColor: AppColors.mintGreen,
              onRefresh: () async {},
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Container(height: 100, color: Colors.blue.shade50),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.byType(CustomScrollView), findsOneWidget);
    });
  });
}
