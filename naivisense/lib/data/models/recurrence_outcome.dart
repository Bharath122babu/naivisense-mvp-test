/// Server disposition of follow-up booking, separate from the committed care.
class RecurrenceOutcome {
  final String status;
  final List<Map<String, dynamic>> assignments;
  const RecurrenceOutcome({required this.status, required this.assignments});

  static RecurrenceOutcome? fromJson(dynamic value) {
    if (value == null) return null;
    if (value is! Map ||
        value['status'] is! String ||
        value['assignments'] is! List) {
      return const RecurrenceOutcome(status: 'unknown', assignments: []);
    }
    return RecurrenceOutcome(
      status: value['status'] as String,
      assignments: (value['assignments'] as List)
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList(growable: false),
    );
  }

  String? get warning {
    if (status == 'disabled') {
      return 'Your care record is saved. Automatic routine booking is disabled; '
          'no next session was booked by this action. Review the schedule separately.';
    }
    if (status == 'ready' && !assignments.any((a) => a['status'] == 'blocked'))
      return null;
    final codes = assignments
        .where((a) => a['status'] == 'blocked')
        .map((a) => a['code'])
        .whereType<String>()
        .toSet();
    return 'Your care record is saved. The next routine booking needs review; '
        'do not submit the saved record again. Check clinician availability and the schedule.'
        '${codes.isEmpty ? '' : '\nBooking status: ${codes.join(', ')}'}';
  }
}
