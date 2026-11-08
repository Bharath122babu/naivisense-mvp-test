import 'package:intl/intl.dart';

/// UTC is only a container for wall-clock components here, not an actual instant.
/// Never convert this representation to the device's timezone.
DateTime appointmentWallTime(String value) => DateTime.parse('${value}Z');
String appointmentDate(DateTime value) =>
    DateFormat('dd MMM yyyy').format(value);
String appointmentTime(DateTime value) => DateFormat('hh:mm a').format(value);
String appointmentWallPayload(DateTime date, int hour, int minute) =>
    DateTime.utc(
      date.year,
      date.month,
      date.day,
      hour,
      minute,
    ).toIso8601String().replaceFirst('Z', '');
