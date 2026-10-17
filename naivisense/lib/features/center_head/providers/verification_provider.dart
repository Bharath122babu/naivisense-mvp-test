import 'package:naivisense/data/services/resource_cache.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/verification_repository.dart';
import '../../../data/services/error_handler_service.dart';

/// `GET /verification/pending` — for center_head, every pending item at
/// the centre (no filter, unlike the therapist-scoped caseload filter
/// applied server-side for that role). Independent of the Dashboard's
/// own `centerPendingVerificationsProvider` (`center_head_provider.dart`,
/// left untouched — it only ever needs a count, this screen needs the
/// full items) — both wrap the same repository call, no new endpoint.
final verificationListProvider =
    FutureProvider.autoDispose<List<VerificationItem>>(
      (ref) => resourceRead(
        ref,
        resource: 'verifications',
        load: () => ref.read(verificationRepositoryProvider).getPending(),
      ),
    );

class VerificationResolveState {
  final bool loading;
  final String? error;
  final bool success;
  const VerificationResolveState({this.loading = false, this.error, this.success = false});
  VerificationResolveState copyWith({bool? loading, String? error, bool? success}) =>
      VerificationResolveState(
        loading: loading ?? this.loading,
        error: error,
        success: success ?? this.success,
      );
}

/// Approve/reject one submission. Mirrors `ComposeNotificationNotifier`/
/// `RecordPaymentNotifier`'s exact shape. `logId` must be
/// `VerificationItem.logId` (the source log's id), never `.id` — see
/// `verification_repository.dart`'s own doc comment for why.
class VerificationResolveNotifier extends Notifier<VerificationResolveState> {
  @override
  VerificationResolveState build() => const VerificationResolveState();

  Future<bool> resolve({
    required String logId,
    required String status, // approved | rejected
    String? remarks,
  }) async {
    state = state.copyWith(loading: true, error: null);
    try {
      await ref.read(verificationRepositoryProvider).verify(logId: logId, status: status, remarks: remarks);
      ref.invalidate(verificationListProvider);
      state = state.copyWith(loading: false, success: true);
      return true;
    } catch (e) {
      state = state.copyWith(loading: false, error: ErrorHandlerService.handle(e).message);
      return false;
    }
  }
}

final verificationResolveProvider =
    NotifierProvider<VerificationResolveNotifier, VerificationResolveState>(
  VerificationResolveNotifier.new,
);
