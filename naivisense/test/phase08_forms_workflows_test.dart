import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/shared/widgets/app_button.dart';
import 'package:naivisense/shared/widgets/app_top_bar.dart';

void main() {
  group('Phase 08 - Form & Button Feedback Behaviors', () {
    testWidgets('AppButton retains its label during loading state without disappearing', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: AppButton(
                label: 'Submit Records',
                loading: true,
                onPressed: () {},
              ),
            ),
          ),
        ),
      );

      expect(find.text('Submit Records'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('AppButton disables click callback while loading to prevent duplicate submissions', (tester) async {
      int clickCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: AppButton(
                label: 'Save Changes',
                loading: true,
                onPressed: () => clickCount++,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Save Changes'));
      await tester.pump();

      expect(clickCount, 0);
    });

    testWidgets('Operational wizard headers display close button and clear subtitles', (tester) async {
      bool closePressed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppTopBar(
              title: 'Schedule Session',
              subtitle: 'Book a therapy slot, domain & recurring plan',
              showAccountMenu: false,
              leading: IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close),
                onPressed: () => closePressed = true,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Schedule Session'), findsOneWidget);
      expect(find.text('Book a therapy slot, domain & recurring plan'), findsOneWidget);
      expect(find.byIcon(Icons.close), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();

      expect(closePressed, isTrue);
    });

    test('Self-healing phone normalization strips duplicate prefixes and whitespace', () {
      String normalize(String input) {
        var phone = input.replaceAll(RegExp(r'[\s\-()]'), '');
        while (phone.startsWith('+91+91') || phone.startsWith('+9191')) {
          phone = '+91${phone.substring(phone.startsWith('+91+91') ? 6 : 5)}';
        }
        if (phone.startsWith('+91+') || phone.startsWith('++')) {
          phone = '+${phone.replaceAll('+', '')}';
        }
        if (RegExp(r'^[6-9]\d{9}$').hasMatch(phone)) {
          phone = '+91$phone';
        }
        return phone;
      }

      expect(normalize('+91+919655817123'), '+919655817123');
      expect(normalize('+91919655817123'), '+919655817123');
      expect(normalize('9655817123'), '+919655817123');
      expect(normalize('+91 96558-17123'), '+919655817123');
      expect(normalize('++919655817123'), '+919655817123');
    });
  });
}
