import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/shared/widgets/document_upload_tile.dart';
import 'package:naivisense/shared/widgets/form_error_summary.dart';
import 'package:naivisense/features/center_head/widgets/step_navigation_buttons.dart';
import 'package:naivisense/shared/widgets/invitation_link_dialog.dart';

void main() {
  testWidgets(
    'long errors and footer remain reachable at 320px with keyboard and large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var reviews = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(2),
              viewInsets: EdgeInsets.only(bottom: 200),
            ),
            child: Scaffold(
              body: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      child: FormErrorSummary(
                        message: List.filled(
                          8,
                          'Check the selected assignment.',
                        ).join(' '),
                        onReview: () => reviews++,
                      ),
                    ),
                  ),
                  StepNavigationButtons(
                    step: 4,
                    totalSteps: 5,
                    loading: false,
                    onBack: () {},
                    onNext: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.ensureVisible(find.text('Review fields'));
      await tester.tap(find.text('Review fields'));
      await tester.pump();
      expect(reviews, 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'document controls expose metadata, removal and a scrollable PDF review',
    (tester) async {
      var removed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DocumentUploadTile(
                label: 'Degree',
                icon: Icons.upload_file,
                bytes: Uint8List.fromList('%PDF-1.7'.codeUnits),
                filename: 'degree.pdf',
                onTap: () {},
                onRemove: () => removed = true,
              ),
            ),
          ),
        ),
      );
      expect(find.text('degree.pdf'), findsOneWidget);
      expect(find.textContaining('KB'), findsOneWidget);
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(find.text('Save PDF for review'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      expect(removed, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('upload selection is disabled while saving', (tester) async {
    var selected = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DocumentUploadTile(
            label: 'Degree',
            icon: Icons.upload_file,
            bytes: null,
            enabled: false,
            onTap: () => selected = true,
          ),
        ),
      ),
    );
    expect(
      tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
      isNull,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(selected, isFalse);
  });
  testWidgets('long invitation stays scrollable at small height', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showInvitationLink(
                context,
                'https://test.invalid/#/accept-invite?token=' +
                    List.filled(100, 'x').join(),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Copy invitation link'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
