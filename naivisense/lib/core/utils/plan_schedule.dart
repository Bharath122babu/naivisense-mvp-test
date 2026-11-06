const _weekdays = [
  'monday',
  'tuesday',
  'wednesday',
  'thursday',
  'friday',
  'saturday',
  'sunday',
];

bool isFlexibleWeekly(String frequency, List<String> weekdays) =>
    frequency == 'weekly' && weekdays.isEmpty;

bool samePlanOccurrence(
  DateTime logged,
  DateTime target, {
  bool flexibleWeek = false,
}) {
  final day = DateTime(logged.year, logged.month, logged.day);
  final first = DateTime(
    target.year,
    target.month,
    flexibleWeek ? target.day - target.weekday + 1 : target.day,
  );
  final end = DateTime(
    first.year,
    first.month,
    first.day + (flexibleWeek ? 7 : 1),
  );
  return !day.isBefore(first) && day.isBefore(end);
}

bool isPlanItemScheduled(
  String frequency,
  List<String> weekdays,
  DateTime date,
) {
  if (frequency != 'weekly' || weekdays.isEmpty) return true;
  final index = date.weekday - 1;
  final name = _weekdays[index];
  return weekdays.any((day) {
    final value = day.trim().toLowerCase();
    return value == name || value == name.substring(0, 3) || value == '$index';
  });
}
