import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/theme/app_theme.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/auth/screens/login_screen.dart';
import 'package:naivisense/features/parent/widget/alert_type_grid.dart';
import 'package:naivisense/features/center_head/widgets/quick_actions_section.dart';
import 'package:naivisense/features/center_head/widgets/two_column_row.dart';
import 'package:naivisense/shared/widgets/app_button.dart';
import 'package:naivisense/shared/widgets/state_widgets.dart' as states;

class _PreviewAuth extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthState(
    status: AuthStatus.unauthenticated,
    error: 'Cannot reach the server. Check your connection and try again.',
  );
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double width = 320,
  double height = 568,
  double scale = 2,
  double keyboard = 0,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [authProvider.overrideWith(_PreviewAuth.new)],
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            viewInsets: EdgeInsets.only(bottom: keyboard),
          ),
          child: child!,
        ),
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('action labels and control borders meet contrast minimums', () {
    for (final color in [
      AppColors.primaryBlue,
      AppColors.success,
      AppColors.error,
      AppColors.warning,
      AppColors.textSecondary,
    ]) {
      expect(
        1.05 / (color.computeLuminance() + .05),
        greaterThanOrEqualTo(4.5),
      );
    }
    expect(
      1.05 / (AppColors.controlBorder.computeLuminance() + .05),
      greaterThanOrEqualTo(3),
    );
  });

  for (final width in [320.0, 768.0, 1280.0]) {
    testWidgets(
      'login keeps fields and password control usable at 200% / $width',
      (tester) async {
        await _pump(
          tester,
          const LoginScreen(),
          width: width,
          height: width == 320 ? 568 : 900,
          keyboard: width == 320 ? 260 : 0,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Join your centre'), findsOneWidget);
        final toggle = find.byTooltip('Show password');
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(find.byTooltip('Hide password'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'shared button wraps a long label and keeps a touch-sized target',
    (tester) async {
      await _pump(
        tester,
        Center(
          child: SizedBox(
            width: 240,
            child: AppButton(
              label: 'Save changes and continue to the next step',
              onPressed: () {},
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(ElevatedButton)).height,
        greaterThanOrEqualTo(48),
      );
      expect(
        tester
            .widget<Text>(
              find.text('Save changes and continue to the next step'),
            )
            .maxLines,
        isNull,
      );
    },
  );

  testWidgets('outlined loading button retains its label', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: AppButton(label: 'Save changes', outlined: true, loading: true),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Save changes'), findsOneWidget);
    expect(
      tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
      isNull,
    );
  });

  testWidgets('error and empty states scroll in short panes', (tester) async {
    await _pump(
      tester,
      SizedBox(
        height: 120,
        child: states.ErrorWidget(
          message:
              'The connection was interrupted. '
              'Your changes are still available. Please try again.',
          onRetry: () {},
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Retry'));
    expect(tester.takeException(), isNull);
    await _pump(
      tester,
      const SizedBox(
        height: 100,
        child: states.EmptyWidget(
          message: 'There are no sessions to display yet.',
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('responsive type is scaled once by Text', (tester) async {
    double? size;
    await _pump(
      tester,
      Builder(
        builder: (context) {
          size = Responsive(context).ssp(16);
          return Text('Care plan', style: TextStyle(fontSize: size));
        },
      ),
      width: 390,
    );
    expect(size, 16);
  });

  testWidgets('alert choices keep full labels and selection at large text', (
    tester,
  ) async {
    String? selected;
    await _pump(
      tester,
      SingleChildScrollView(
        child: AlertTypeGrid(
          alertTypes: const [
            ('diet', Icons.restaurant, 'Diet and nutrition'),
            ('behavior', Icons.psychology, 'Behaviour and emotional wellbeing'),
          ],
          selectedAlertType: 'diet',
          onChanged: (value) => selected = value,
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Behaviour and emotional wellbeing'));
    expect(selected, 'behavior');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'dashboard quick actions grow at large text instead of clipping',
    (tester) async {
      await _pump(
        tester,
        SingleChildScrollView(
          child: QuickActionsSection(
            onEnrollTherapist: () {},
            onRegisterParent: () {},
            onEnrollChild: () {},
          ),
        ),
        width: 768,
        height: 900,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Start a new child enrollment'), findsOneWidget);
    },
  );
  testWidgets('form pairs stack inside narrow desktop panes', (tester) async {
    await _pump(
      tester,
      Center(
        child: SizedBox(
          width: 320,
          child: TwoColumnRow(
            left: TextFormField(
              decoration: const InputDecoration(labelText: 'Parent name'),
            ),
            right: TextFormField(
              decoration: const InputDecoration(labelText: 'Recovery email'),
            ),
          ),
        ),
      ),
      width: 1280,
      scale: 1,
    );
    final fields = find.byType(TextFormField);
    expect(
      tester.getTopLeft(fields.at(0)).dy,
      lessThan(tester.getTopLeft(fields.at(1)).dy),
    );
    expect(tester.takeException(), isNull);
  });
}
