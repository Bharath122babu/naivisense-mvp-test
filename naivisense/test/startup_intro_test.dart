import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/core/widgets/startup_intro.dart';

Widget app({required bool ready, bool reduced = false, VoidCallback? onTap}) =>
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: StartupIntroGate(
          ready: ready,
          child: Scaffold(
            body: TextButton(
              onPressed: onTap ?? () {},
              child: const Text('Account screen'),
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets(
    'intro blocks account actions until ready and completes only once',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(app(ready: true, onTap: () => taps++));
      expect(find.byType(BrandStartupScreen), findsOneWidget);
      await tester.tap(find.text('Account screen'), warnIfMissed: false);
      expect(taps, 0);
      await tester.pump(const Duration(milliseconds: 1429));
      expect(find.byType(BrandStartupScreen), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 379));
      expect(find.byType(BrandStartupScreen), findsOneWidget);
      expect(taps, 0);
      // Allow 1 ms for the controller's floating-point end boundary.
      await tester.pump(const Duration(milliseconds: 2));
      await tester.pump();
      expect(find.byType(BrandStartupScreen), findsNothing);
      await tester.tap(find.text('Account screen'));
      expect(taps, 1);
      await tester.pumpWidget(app(ready: false));
      expect(find.byType(BrandStartupScreen), findsNothing);
    },
  );

  testWidgets('slow session restoration stays covered with useful feedback', (
    tester,
  ) async {
    await tester.pumpWidget(app(ready: false));
    await tester.pump(const Duration(seconds: 9));
    expect(
      find.text('Still connecting. Please check your internet.'),
      findsOneWidget,
    );
    expect(find.byType(BrandStartupScreen), findsOneWidget);
    await tester.pumpWidget(app(ready: true));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(BrandStartupScreen), findsNothing);
  });

  testWidgets(
    'reduced motion skips the decorative delay and waits for real readiness',
    (tester) async {
      await tester.pumpWidget(app(ready: false, reduced: true));
      expect(find.byType(BrandStartupScreen), findsOneWidget);
      expect(
        tester
            .widget<BrandStartupScreen>(find.byType(BrandStartupScreen))
            .reducedMotion,
        isTrue,
      );
      await tester.pumpWidget(app(ready: true, reduced: true));
      await tester.pump();
      expect(find.byType(BrandStartupScreen), findsNothing);
    },
  );

  testWidgets('leaving startup early cancels its timers and tickers', (
    tester,
  ) async {
    await tester.pumpWidget(app(ready: false));
    await tester.pumpWidget(const MaterialApp(home: Text('Closed')));
    await tester.pump(const Duration(seconds: 10));
    expect(tester.takeException(), isNull);
  });

  for (final size in [
    const Size(320, 568),
    const Size(844, 390),
    const Size(768, 1024),
  ]) {
    testWidgets('intro fits $size and enlarged text', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(2)),
            child: BrandStartupScreen(reducedMotion: true),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('NaiviSense'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'bundled original artwork renders and captures the phone preview',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const key = Key('intro-preview');
      final font = FontLoader('NaiviIntro');
      font.addFont(rootBundle.load('assets/brand/Inter.ttf'));
      await tester.runAsync(font.load);
      await tester.pumpWidget(
        const MaterialApp(
          home: RepaintBoundary(
            key: key,
            child: BrandStartupScreen(reducedMotion: true),
          ),
        ),
      );
      await tester.runAsync(
        () => precacheImage(
          const AssetImage(BrandStartupScreen.logoAsset),
          tester.element(find.byType(BrandStartupScreen)),
        ),
      );
      await tester.pump();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(key),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File('build/test-artifacts/intro-preview.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(png!.buffer.asUint8List());
        image.dispose();
      });
      expect(tester.takeException(), isNull);
    },
  );
}
