import 'package:naivisense/core/utils/calendar_date.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/api_service.dart';
import '../services/error_handler_service.dart';

final reportsRepositoryProvider = Provider<ReportsRepository>(
  (ref) => ReportsRepository(ref.read(apiServiceProvider)),
);

/// One ISO week's session stats, as returned by `GET /reports/progress`'s
/// `sessions_by_week` (see `backend/src/modules/reports/reports.service.ts`).
class WeeklyStat {
  final int week;
  final int total;
  final int completed;
  final double? avgAttention;
  final double? avgCommunication;
  final double? avgMotor;
  final double? avgBehavior;

  const WeeklyStat({
    required this.week,
    required this.total,
    required this.completed,
    this.avgAttention,
    this.avgCommunication,
    this.avgMotor,
    this.avgBehavior,
  });

  /// Average of whichever of the 4 domain averages are present for this
  /// week — same "average of all 4 domains" approach already used for the
  /// Progress tab's trend chart, applied per-week instead of per-session.
  double? get avgOverall {
    final vals = [
      avgAttention,
      avgCommunication,
      avgMotor,
      avgBehavior,
    ].whereType<double>().toList();
    if (vals.isEmpty) return null;
    return vals.reduce((a, b) => a + b) / vals.length;
  }

  factory WeeklyStat.fromJson(Map<String, dynamic> j) => WeeklyStat(
    week: (j['week'] as num?)?.toInt() ?? 0,
    total: (j['total'] as num?)?.toInt() ?? 0,
    completed: (j['completed'] as num?)?.toInt() ?? 0,
    avgAttention: (j['avg_attention'] as num?)?.toDouble(),
    avgCommunication: (j['avg_communication'] as num?)?.toDouble(),
    avgMotor: (j['avg_motor'] as num?)?.toDouble(),
    avgBehavior: (j['avg_behavior'] as num?)?.toDouble(),
  );
}

class ProgressReport {
  final String childId;
  final List<WeeklyStat> sessionsByWeek;
  final int totalLogged;
  final int approvedLogged;
  final double compliancePct;

  const ProgressReport({
    required this.childId,
    required this.sessionsByWeek,
    required this.totalLogged,
    required this.approvedLogged,
    required this.compliancePct,
  });

  int get totalSessions => sessionsByWeek.fold(0, (sum, w) => sum + w.total);

  int get completedSessions =>
      sessionsByWeek.fold(0, (sum, w) => sum + w.completed);

  factory ProgressReport.fromJson(Map<String, dynamic> j) {
    final weeks = (j['sessions_by_week'] as List<dynamic>?) ?? const [];
    final compliance = (j['compliance'] as Map<String, dynamic>?) ?? const {};

    return ProgressReport(
      childId: j['child_id'] as String? ?? '',
      sessionsByWeek: weeks
          .map((e) => WeeklyStat.fromJson(e as Map<String, dynamic>))
          .toList(),
      totalLogged: (compliance['total_logged'] as num?)?.toInt() ?? 0,
      approvedLogged: (compliance['approved'] as num?)?.toInt() ?? 0,
      compliancePct: (compliance['percentage'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class ReportsRepository {
  final ApiService _api;
  ReportsRepository(this._api);

  Future<ProgressReport> getProgress({
    required String childId,
    required DateTime from,
    required DateTime to,
  }) async {
    try {
      final res = await _api.get(
        '/reports/progress',
        params: {
          'childId': childId,
          'from': calendarDate(from),
          'to': calendarDate(to),
        },
      );
      return ProgressReport.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }
}
