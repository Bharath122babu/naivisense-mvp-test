// Coverage for `AppToast` (`lib/shared/widgets/app_toast.dart`) — the
// top-left, auto-dismissing error notification introduced during an
// app-wide error-handling audit as the replacement for ad-hoc
// `ScaffoldMessenger` snackbars on transient errors.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/shared/widgets/app_toast.dart';

Widget _harness(void Function(BuildContext) onPressed) {
  return MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.bottomRight,
        child: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => onPressed(context),
            child: const Text('trigger'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('shows the error message when triggered', (tester) async {
    await tester.pumpWidget(_harness((c) => AppToast.showError(c, 'Something went wrong')));

    await tester.tap(find.text('trigger'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Something went wrong'), findsOneWidget);
  });

  testWidgets('auto-dismisses after 5 seconds', (tester) async {
    await tester.pumpWidget(_harness((c) => AppToast.showError(c, 'Auto dismiss me')));

    await tester.tap(find.text('trigger'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Auto dismiss me'), findsOneWidget);

    // Well before the 5-second life window elapses, it's still showing.
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Auto dismiss me'), findsOneWidget);

    // Let the life window run out and the exit animation fully settle.
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    expect(find.text('Auto dismiss me'), findsNothing);
  });

  testWidgets('the manual close (x) button dismisses it immediately', (tester) async {
    await tester.pumpWidget(_harness((c) => AppToast.showError(c, 'Close me')));

    await tester.tap(find.text('trigger'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Close me'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    expect(find.text('Close me'), findsNothing);
  });

  testWidgets('a second error replaces the first instead of stacking', (tester) async {
    var callCount = 0;
    await tester.pumpWidget(_harness((c) {
      callCount++;
      AppToast.showError(c, callCount == 1 ? 'First error' : 'Second error');
    }));

    await tester.tap(find.text('trigger'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('First error'), findsOneWidget);

    await tester.tap(find.text('trigger'));
    await tester.pump();
    // The replaced toast's exit (220ms) and the new one's entrance (260ms)
    // both need to finish — well short of either's 5-second life, so a
    // plain settle here would run straight past the new toast's own timer.
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('First error'), findsNothing);
    expect(find.text('Second error'), findsOneWidget);
  });

  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets('renders without overflow at ${width.toInt()}px', (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_harness((c) => AppToast.showError(
            c,
            'A fairly long error message that could wrap across more than one line on a narrow screen',
          )));
      await tester.tap(find.text('trigger'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.takeException(), isNull);
    });
  }
}
