import 'package:naivisense/data/services/resource_cache.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/payment.dart';
import '../../../data/repositories/payments_repository.dart';
import '../../../data/services/error_handler_service.dart';

/// Relocated from `payments_screen.dart` (were private `_paymentsProvider`/
/// `_summaryProvider` there) and made public so `RecordPaymentNotifier`
/// below can invalidate them after a successful create — same pattern
/// `ParentEnrollmentNotifier` already uses for `parentsProvider`/
/// `allParentsProvider`. Same repository calls, unchanged behavior.
final paymentsListProvider = FutureProvider.autoDispose<List<PaymentModel>>(
  (ref) => resourceRead(
    ref,
    resource: 'payments',
    load: () => ref.read(paymentsRepositoryProvider).getPayments(),
  ),
);

final paymentsSummaryProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>(
      (ref) => resourceRead(
        ref,
        resource: 'payments',
        load: () => ref.read(paymentsRepositoryProvider).getSummary(),
      ),
    );

class RecordPaymentState {
  final bool loading;
  final String? error;
  final bool success;
  const RecordPaymentState({this.loading = false, this.error, this.success = false});
  RecordPaymentState copyWith({bool? loading, String? error, bool? success}) =>
      RecordPaymentState(
        loading: loading ?? this.loading,
        error: error,
        success: success ?? this.success,
      );
}

/// Wires up the existing, previously-unused `PaymentsRepository
/// .createPayment()` — no new backend call, just the first UI entry point
/// for it. Mirrors `ParentEnrollmentNotifier`'s exact shape.
class RecordPaymentNotifier extends Notifier<RecordPaymentState> {
  @override
  RecordPaymentState build() => const RecordPaymentState();

  Future<bool> submit(Map<String, dynamic> data) async {
    state = state.copyWith(loading: true, error: null);
    try {
      await ref.read(paymentsRepositoryProvider).createPayment(data);
      ref.invalidate(paymentsListProvider);
      ref.invalidate(paymentsSummaryProvider);
      state = state.copyWith(loading: false, success: true);
      return true;
    } catch (e) {
      state = state.copyWith(loading: false, error: ErrorHandlerService.handle(e).message);
      return false;
    }
  }
}

final recordPaymentProvider =
    NotifierProvider<RecordPaymentNotifier, RecordPaymentState>(
  RecordPaymentNotifier.new,
);
