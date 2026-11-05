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
