class ScheduledSessionModel {
  final String therapyType;
  final List<int> days;
  final String fromTime;
  final String toTime;

  /// 'online' | 'offline' — from `Child.therapists[].schedule.enrollment_mode`,
  /// a real field the backend already stores (not invented). Nullable/empty
  /// is handled gracefully rather than assumed.
  final String? enrollmentMode;

  // NEW
  final bool hasPendingAttendance;
  final DateTime? pendingAttendanceDate;

  const ScheduledSessionModel({
    required this.therapyType,
    required this.days,
    required this.fromTime,
    required this.toTime,
    required this.hasPendingAttendance,
    this.enrollmentMode,
    this.pendingAttendanceDate,
  });

  factory ScheduledSessionModel.fromJson(Map<String, dynamic> json) {
    return ScheduledSessionModel(
      therapyType: json['therapyType'] ?? '',
      days: (json['days'] as List<dynamic>? ?? [])
          .map((e) => e as int)
          .toList(),
      fromTime: json['fromTime'] ?? '',
      toTime: json['toTime'] ?? '',
      enrollmentMode: json['enrollmentMode'] as String?,

      // NEW
      hasPendingAttendance: json['hasPendingAttendance'] ?? false,
      pendingAttendanceDate: json['pendingAttendanceDate'] != null
          ? DateTime.parse(json['pendingAttendanceDate'])
          : null,
    );
  }

  static const List<String> _weekDays = [
    'Sun',
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
  ];

  String get daysLabel => days
      .map((d) => d >= 0 && d < _weekDays.length ? _weekDays[d] : d.toString())
      .join(', ');

  String get timeLabel => '$fromTime - $toTime';
}
