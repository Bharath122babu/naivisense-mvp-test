// Coverage for the redesigned Centre Head Payments module (Direction B —
// Data Table Admin, picked by the user from 3 mockup directions):
// - `PaymentCard` — now the mobile row, needs resolved parent/child
//   *names* and shows actions for all 4 statuses (not just Mark Paid).
// - `PaymentsScreen` — Record Payment entry point unchanged; new
//   search/status-filter behavior and Mark Failed/Refund call sites.
// - `RecordPaymentForm` — same fields/validation/payload, new
//   breakpoint-aware layout (2-column tablet/desktop, live preview
//   panel on desktop).
// `PaymentsSummary`/`SummaryChip` are removed entirely (Direction B
// replaces the tile grid with an inline summary strip) — no longer
// tested here.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/payment.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/repositories/payments_repository.dart';
import 'package:naivisense/features/center_head/providers/center_head_provider.dart';
import 'package:naivisense/features/center_head/screens/payments_screen.dart';
import 'package:naivisense/features/center_head/widgets/payment_card.dart';
import 'package:naivisense/features/center_head/widgets/record_payment_form.dart';

// -- Fixtures ----------------------------------------------------------

PaymentModel _payment({
  String id = 'pay1',
  String parentId = 'p1',
  String? childId,
  String type = 'session_fee',
  int amountPaise = 150000,
  String status = 'pending',
  String? notes,
  DateTime? createdAt,
}) {
  return PaymentModel(
    id: id,
    parentId: parentId,
    childId: childId,
    type: type,
    amountPaise: amountPaise,
    currency: 'INR',
    status: status,
    notes: notes,
    createdAt: createdAt ?? DateTime(2026, 1, 10),
  );
}

final _parents = [
  UserModel(
    id: 'p1',
    name: 'Priya Sharma',
    phone: '98765 00000',
    role: 'parent',
  ),
  UserModel(
    id: 'p2',
    name: 'Kavitha Menon',
    phone: '98765 11111',
    role: 'parent',
  ),
];

final _children = [
  ChildModel(
    id: 'c1',
    name: 'Aarav Sharma',
    ageYears: 6,
    diagnosis: const [],
    severity: 'mild',
    centerId: 'center1',
    therapists: const [],
    parentId: 'p1',
  ),
];

/// Avoids any real network call. `implements` only requires the
/// repository's public surface — `PaymentsRepository`'s private `_api`
/// field, declared in a different library, isn't part of that contract.
class _FakePaymentsRepository implements PaymentsRepository {
  _FakePaymentsRepository({
    this.throwOnCreate = false,
    List<PaymentModel>? payments,
  }) : payments = payments ?? [_payment()];

  final bool throwOnCreate;
  final List<PaymentModel> payments;
  int createCalls = 0;
  Map<String, dynamic>? lastCreatePayload;
  final List<(String id, String status)> statusUpdates = [];

  @override
  Future<List<PaymentModel>> getPayments({String? childId}) async => payments;

  @override
  Future<Map<String, dynamic>> getSummary() async => {
    'count': 5,
    'total_pending_paise': 20000,
    'total_paid_paise': 300000,
  };

  @override
  Future<PaymentModel> createPayment(Map<String, dynamic> data) async {
    createCalls++;
    lastCreatePayload = data;
    if (throwOnCreate) throw Exception('network error');
    return _payment(id: 'new-pay');
  }

  @override
  Future<PaymentModel> updateStatus(
    String id,
    String status, {
    String? razorpayPaymentId,
  }) async {
    statusUpdates.add((id, status));
    return _payment(id: id, status: status);
  }
}

List<Override> _providerOverrides(_FakePaymentsRepository repo) => [
  paymentsRepositoryProvider.overrideWithValue(repo),
  allParentsProvider.overrideWith((ref) async => _parents),
  centerChildrenProvider.overrideWith((ref) async => _children),
];

Future<void> _pumpAt(
  WidgetTester tester,
  double width,
  Widget child, {
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(home: child),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  // -- PaymentCard (mobile row) ---------------------------------------------

  group('PaymentCard', () {
    testWidgets(
      'Shows parent/child, type, amount, date, status badge, and notes',
      (tester) async {
        await _pumpAt(
          tester,
          390,
          Scaffold(
            body: SingleChildScrollView(
              child: PaymentCard(
                payment: _payment(status: 'pending', notes: 'Term 1 fee'),
                parentName: 'Priya Sharma',
                childName: 'Aarav Sharma',
                onMarkPaid: () {},
                onMarkFailed: () {},
                onRefund: () {},
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Priya Sharma'), findsOneWidget);
        expect(find.textContaining('Aarav Sharma'), findsOneWidget);
        expect(find.textContaining('Session Fee'), findsOneWidget);
        expect(find.text('₹1500'), findsOneWidget);
        expect(find.text('Pending'), findsOneWidget);
        expect(find.text('Term 1 fee'), findsOneWidget);
        expect(find.text('Mark Paid'), findsOneWidget);
        expect(find.text('Mark Failed'), findsOneWidget);
      },
    );

    testWidgets('No child linked shows the italic placeholder', (tester) async {
      await _pumpAt(
        tester,
        390,
        Scaffold(
          body: SingleChildScrollView(
            child: PaymentCard(
              payment: _payment(status: 'pending'),
              parentName: 'Priya Sharma',
              onMarkPaid: () {},
              onMarkFailed: () {},
              onRefund: () {},
            ),
          ),
        ),
      );
      expect(find.textContaining('No child linked'), findsOneWidget);
    });

    testWidgets('A paid payment shows a Refund action, not Mark Paid', (
      tester,
    ) async {
      await _pumpAt(
        tester,
        390,
        Scaffold(
          body: SingleChildScrollView(
            child: PaymentCard(
              payment: _payment(status: 'paid'),
              parentName: 'Priya Sharma',
              onMarkPaid: () {},
              onMarkFailed: () {},
              onRefund: () {},
            ),
          ),
        ),
      );
      expect(find.text('Paid'), findsOneWidget);
      expect(find.text('Mark Paid'), findsNothing);
      expect(find.text('Refund'), findsOneWidget);
    });

    testWidgets(
      'A failed payment shows the Failed badge and a Retry Payment action',
      (tester) async {
        await _pumpAt(
          tester,
          390,
          Scaffold(
            body: SingleChildScrollView(
              child: PaymentCard(
                payment: _payment(status: 'failed'),
                parentName: 'Priya Sharma',
                onMarkPaid: () {},
                onMarkFailed: () {},
                onRefund: () {},
              ),
            ),
          ),
        );
        expect(find.text('Failed'), findsOneWidget);
        expect(find.text('Retry Payment'), findsOneWidget);
        expect(find.text('Mark Paid'), findsNothing);
      },
    );

    testWidgets('A refunded payment shows no actions', (tester) async {
      await _pumpAt(
        tester,
        390,
        Scaffold(
          body: SingleChildScrollView(
            child: PaymentCard(
              payment: _payment(status: 'refunded'),
              parentName: 'Priya Sharma',
              onMarkPaid: () {},
              onMarkFailed: () {},
              onRefund: () {},
            ),
          ),
        ),
      );
      expect(find.text('Refunded'), findsOneWidget);
      expect(find.text('Mark Paid'), findsNothing);
      expect(find.text('Refund'), findsNothing);
    });
  });

  // -- PaymentsScreen: Record Payment entry point ---------------------------

  group('PaymentsScreen — Record Payment entry point', () {
    Future<void> pumpScreen(
      WidgetTester tester,
      double width,
      _FakePaymentsRepository repo,
    ) async {
      await _pumpAt(
        tester,
        width,
        const PaymentsScreen(),
        overrides: _providerOverrides(repo),
      );
    }

    testWidgets('Desktop shows an AppBar "Record Payment" action, no FAB', (
      tester,
    ) async {
      await pumpScreen(tester, 1280, _FakePaymentsRepository());
      expect(tester.takeException(), isNull);
      expect(
        find.widgetWithText(FilledButton, 'Record Payment'),
        findsOneWidget,
      );
      expect(find.byType(FloatingActionButton), findsNothing);
    });

    testWidgets('Tablet shows an AppBar "Record Payment" action, no FAB', (
      tester,
    ) async {
      await pumpScreen(tester, 768, _FakePaymentsRepository());
      expect(tester.takeException(), isNull);
      expect(
        find.widgetWithText(FilledButton, 'Record Payment'),
        findsOneWidget,
      );
      expect(find.byType(FloatingActionButton), findsNothing);
    });

    testWidgets('Mobile shows a FAB, no AppBar action', (tester) async {
      await pumpScreen(tester, 390, _FakePaymentsRepository());
      expect(tester.takeException(), isNull);
      expect(find.byType(FloatingActionButton), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Record Payment'), findsNothing);
    });

    testWidgets('Tapping the desktop action opens the Record Payment dialog', (
      tester,
    ) async {
      await pumpScreen(tester, 1280, _FakePaymentsRepository());
      await tester.tap(find.widgetWithText(FilledButton, 'Record Payment'));
      await tester.pumpAndSettle();

      expect(
        find.text('Record Payment'),
        findsWidgets,
      ); // dialog title + button
      expect(find.text('Parent'), findsOneWidget);
      expect(find.text('Payment Type'), findsOneWidget);
      expect(find.text('Amount (₹)'), findsOneWidget);
    });

    testWidgets(
      'Tapping the mobile FAB opens the full-screen Record Payment page',
      (tester) async {
        await pumpScreen(tester, 390, _FakePaymentsRepository());
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();

        expect(find.text('Parent'), findsOneWidget);
        expect(find.text('Payment Type'), findsOneWidget);
        // A full-screen page push, not a dialog.
        expect(find.byType(Dialog), findsNothing);
      },
    );
  });

  // -- PaymentsScreen: search/filter + status actions -----------------------

  group('PaymentsScreen — filtering and status actions', () {
    testWidgets(
      'failed payment retry uses the backend pending transition and preserves paise',
      (tester) async {
        final repo = _FakePaymentsRepository(
          payments: [_payment(status: 'failed', amountPaise: 12345)],
        );
        await _pumpAt(
          tester,
          390,
          const PaymentsScreen(),
          overrides: _providerOverrides(repo),
        );
        expect(find.text('₹123.45'), findsOneWidget);
        await tester.tap(find.text('Retry Payment'));
        await tester.pumpAndSettle();
        expect(repo.statusUpdates, [('pay1', 'pending')]);
      },
    );
    final mixedPayments = [
      _payment(
        id: 'pay-pending',
        parentId: 'p1',
        childId: 'c1',
        status: 'pending',
      ),
      _payment(
        id: 'pay-paid',
        parentId: 'p2',
        type: 'subscription',
        status: 'paid',
      ),
    ];

    testWidgets('Searching by parent name filters the mobile list', (
      tester,
    ) async {
      final repo = _FakePaymentsRepository(payments: mixedPayments);
      await _pumpAt(
        tester,
        390,
        const PaymentsScreen(),
        overrides: _providerOverrides(repo),
      );

      expect(find.text('Priya Sharma'), findsOneWidget);
      expect(find.text('Kavitha Menon'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'Kavitha');
      await tester.pumpAndSettle();

      expect(find.text('Priya Sharma'), findsNothing);
      expect(find.text('Kavitha Menon'), findsOneWidget);
    });

    testWidgets('Tapping Mark Failed calls updateStatus with "failed"', (
      tester,
    ) async {
      final repo = _FakePaymentsRepository(payments: mixedPayments);
      await _pumpAt(
        tester,
        390,
        const PaymentsScreen(),
        overrides: _providerOverrides(repo),
      );

      await tester.tap(find.text('Mark Failed'));
      await tester.pumpAndSettle();

      expect(repo.statusUpdates, contains(('pay-pending', 'failed')));
    });

    testWidgets('summary uses actual API fields and retains paise', (
      tester,
    ) async {
      final repo = _FakePaymentsRepository(payments: mixedPayments);
      await _pumpAt(
        tester,
        1280,
        const PaymentsScreen(),
        overrides: _providerOverrides(repo),
      );
      expect(
        find.textContaining('₹3000.00', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('₹200.00', findRichText: true),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('cancelling refund leaves the record unchanged', (
      tester,
    ) async {
      final repo = _FakePaymentsRepository(payments: mixedPayments);
      await _pumpAt(
        tester,
        390,
        const PaymentsScreen(),
        overrides: _providerOverrides(repo),
      );
      await tester.tap(find.text('Refund'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(repo.statusUpdates, isEmpty);
    });

    testWidgets('Tapping Refund calls updateStatus with "refunded"', (
      tester,
    ) async {
      final repo = _FakePaymentsRepository(payments: mixedPayments);
      await _pumpAt(
        tester,
        390,
        const PaymentsScreen(),
        overrides: _providerOverrides(repo),
      );

      await tester.tap(find.text('Refund'));
      await tester.pumpAndSettle();
      expect(repo.statusUpdates, isEmpty);
      expect(
        find.textContaining('It does not transfer money.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Record refund'));
      await tester.pumpAndSettle();
      expect(repo.statusUpdates, contains(('pay-paid', 'refunded')));
    });

    testWidgets(
      'Desktop table renders a header row and both fixture payments',
      (tester) async {
        final repo = _FakePaymentsRepository(payments: mixedPayments);
        await _pumpAt(
          tester,
          1280,
          const PaymentsScreen(),
          overrides: _providerOverrides(repo),
        );

        expect(tester.takeException(), isNull);
        expect(find.text('PARENT / CHILD'), findsOneWidget);
        expect(find.text('Priya Sharma'), findsOneWidget);
        expect(find.text('Kavitha Menon'), findsOneWidget);
      },
    );

    testWidgets('Filter rail does not overflow on a short desktop viewport', (
      tester,
    ) async {
      // Regression: the rail's search + status list + type list + date
      // preset can be taller than a real laptop window (e.g. 800px) even
      // though every test above used a generous 1600px-tall surface.
      final repo = _FakePaymentsRepository(payments: mixedPayments);
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: _providerOverrides(repo),
          child: const MaterialApp(home: PaymentsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });

  // -- RecordPaymentForm: validation + submission ---------------------------

  group('RecordPaymentForm', () {
    Future<void> pumpForm(
      WidgetTester tester,
      _FakePaymentsRepository repo, {
      VoidCallback? onDone,
    }) async {
      await _pumpAt(
        tester,
        390,
        Scaffold(
          body: SingleChildScrollView(child: RecordPaymentForm(onDone: onDone)),
        ),
        overrides: _providerOverrides(repo),
      );
    }

    testWidgets('Submitting empty shows required-field errors, no API call', (
      tester,
    ) async {
      final repo = _FakePaymentsRepository();
      await pumpForm(tester, repo);

      await tester.tap(find.widgetWithText(ElevatedButton, 'Record Payment'));
      await tester.pumpAndSettle();

      expect(find.text('Parent is required'), findsOneWidget);
      expect(find.text('Payment type is required'), findsOneWidget);
      expect(find.text('Amount is required'), findsOneWidget);
      expect(repo.createCalls, 0);
    });

    testWidgets('An amount of 0 fails validation', (tester) async {
      final repo = _FakePaymentsRepository();
      await pumpForm(tester, repo);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'e.g. 1500'),
        '0',
      );
      await tester.tap(find.widgetWithText(ElevatedButton, 'Record Payment'));
      await tester.pumpAndSettle();

      expect(find.text('Amount must be greater than 0'), findsOneWidget);
      expect(repo.createCalls, 0);
    });

    testWidgets(
      'A valid submission calls createPayment exactly once with the correct payload',
      (tester) async {
        final repo = _FakePaymentsRepository();
        var doneCalled = false;
        await pumpForm(tester, repo, onDone: () => doneCalled = true);

        // Parent dropdown is the first of the three.
        final dropdowns = find.byType(DropdownButtonFormField<String>);
        await tester.tap(dropdowns.at(0));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Priya Sharma').last);
        await tester.pumpAndSettle();

        // Payment type dropdown is the third.
        await tester.tap(dropdowns.at(2));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Session Fee').last);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'e.g. 1500'),
          '1500',
        );
        await tester.tap(find.widgetWithText(ElevatedButton, 'Record Payment'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(repo.createCalls, 1);
        expect(repo.lastCreatePayload!['parent_id'], 'p1');
        expect(repo.lastCreatePayload!['type'], 'session_fee');
        expect(repo.lastCreatePayload!['amount_paise'], 150000);
        expect(repo.lastCreatePayload!.containsKey('child_id'), isFalse);
        expect(doneCalled, isTrue);
      },
    );

    testWidgets(
      'A failed submission shows an inline error and does not call onDone',
      (tester) async {
        final repo = _FakePaymentsRepository(throwOnCreate: true);
        var doneCalled = false;
        await pumpForm(tester, repo, onDone: () => doneCalled = true);

        final dropdowns = find.byType(DropdownButtonFormField<String>);
        await tester.tap(dropdowns.at(0));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Priya Sharma').last);
        await tester.pumpAndSettle();

        await tester.tap(dropdowns.at(2));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Other').last);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'e.g. 1500'),
          '500',
        );
        await tester.tap(find.widgetWithText(ElevatedButton, 'Record Payment'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(repo.createCalls, 1);
        // ErrorHandlerService.handle() renders a plain Exception's own
        // Safe fallback text never echoes an arbitrary exception.
        expect(
          find.textContaining(
            'Something went wrong. Please try again or contact support.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('network error'), findsNothing);
        expect(doneCalled, isFalse);
      },
    );

    testWidgets('Desktop shows the live receipt preview panel', (tester) async {
      final repo = _FakePaymentsRepository();
      await _pumpAt(
        tester,
        1280,
        Scaffold(body: SingleChildScrollView(child: const RecordPaymentForm())),
        overrides: _providerOverrides(repo),
      );

      expect(find.text('RECEIPT PREVIEW'), findsOneWidget);
      expect(find.text('No parent selected yet'), findsOneWidget);
    });

    for (final width in [390.0, 768.0, 1280.0]) {
      testWidgets('Renders without overflow at ${width.toInt()}px', (
        tester,
      ) async {
        await _pumpAt(
          tester,
          width,
          Scaffold(
            body: SingleChildScrollView(child: const RecordPaymentForm()),
          ),
          overrides: _providerOverrides(_FakePaymentsRepository()),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });
}
