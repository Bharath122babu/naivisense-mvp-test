import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/api_service.dart';
import '../services/error_handler_service.dart';

final verificationRepositoryProvider = Provider<VerificationRepository>(
  (ref) => VerificationRepository(ref.read(apiServiceProvider)),
);

/// Matches `VerificationModel` (`backend/src/models/verification.model.ts`)
/// exactly — confirmed by direct schema read, not assumed. Fixed 3
/// pre-existing bugs this turn (this repository is shared with
/// Therapist, so kept minimal — see the file-level comment on
/// `VerificationRepository.verify` for the 4th, related fix):
/// 1. Was reading `j['type']` (doesn't exist) instead of the real
///    `log_type` field, so every item silently defaulted to the
///    hardcoded `'home_task'` regardless of its actual type.
/// 2. `mediaUrl`/`note` were read from `media_url`/`note` — neither
///    field exists anywhere on this model (the real photo/notes live on
///    the *source* `HomeTaskLog`/`MealLog`, which no endpoint reachable
///    by this repository's callers exposes) — removed rather than left
///    permanently null, per "do not expose fake/unsupported fields".
/// 3. `remarks` (a real field on the model — non-null once resolved)
///    was never read at all.
class VerificationItem {
  final String id; // the Verification record's own _id — list/key only
  final String
  logId; // the SOURCE log's id — this is what POST /verification/:logId expects, NOT `id`
  final String childId;
  final String logType; // home | diet | attendance
  final String status; // pending | approved | rejected
  final String? remarks;
  final Map<String, dynamic> submission;
  final DateTime createdAt;

  const VerificationItem({
    required this.id,
    required this.logId,
    required this.childId,
    required this.logType,
    required this.status,
    this.remarks,
    this.submission = const {},
    required this.createdAt,
  });

  String get typeLabel => switch (logType) {
    'home' => 'Home Task',
    'diet' => 'Diet',
    'attendance' => 'Attendance',
    _ => 'Unknown',
  };

  bool get isPending => status == 'pending';

  factory VerificationItem.fromJson(Map<String, dynamic> j) => VerificationItem(
    id: j['_id'] as String? ?? '',
    logId: j['log_id'] as String? ?? '',
    childId: j['child_id'] as String? ?? '',
    logType: j['log_type'] as String? ?? '',
    status: j['status'] as String? ?? 'pending',
    remarks: j['remarks'] as String?,
    submission: Map<String, dynamic>.from(j['submission'] as Map? ?? {}),
    createdAt:
        DateTime.tryParse(j['created_at'] as String? ?? '') ?? DateTime.now(),
  );
}

class VerificationRepository {
  final ApiService _api;
  VerificationRepository(this._api);

  Future<List<VerificationItem>> getPending() async {
    try {
      final res = await _api.get('/verification/pending');
      final list = res.data as List<dynamic>;
      return list
          .map((e) => VerificationItem.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  /// `logId` must be the item's `VerificationItem.logId` (the source
  /// log's id) — the backend resolves `VerificationModel.findOne({
  /// log_id: logId })`, so posting the Verification record's own `id`
  /// instead would 404. Confirmed directly against
  /// `verification.service.ts`.
  ///
  /// Fixed: previously sent `{'feedback': ...}` — the real schema
  /// (`VerifySchema`) has no `feedback` key, so Zod silently dropped it
  /// and every submitted remark was lost server-side. Sends `remarks`
  /// now, matching the schema exactly.
  Future<VerificationItem> verify({
    required String logId,
    required String status, // approved | rejected
    String? remarks,
  }) async {
    try {
      final res = await _api.post(
        '/verification/$logId',
        data: {
          'status': status,
          if (remarks != null && remarks.trim().isNotEmpty)
            'remarks': remarks.trim(),
        },
      );
      return VerificationItem.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }
}
