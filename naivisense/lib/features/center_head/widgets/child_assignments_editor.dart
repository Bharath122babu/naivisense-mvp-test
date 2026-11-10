import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../data/models/user.dart';
import '../../../data/models/schedule_entry.dart';
import 'schedule_picker.dart';

Future<List<Map<String, dynamic>>?> editChildAssignments(
  BuildContext context,
  List<Map<String, dynamic>> initial,
  List<UserModel> clinicians,
  Map<String, String> therapyLabels,
) async {
  final rows = (jsonDecode(jsonEncode(initial)) as List)
      .map((row) => Map<String, dynamic>.from(row as Map))
      .toList();
  String? error;
  Map<String, dynamic> blankSchedule() => {
    'enrollment_mode': 'offline',
    'days': <int>[],
    'from_time': '09:00',
    'to_time': '10:00',
  };
  return showDialog<List<Map<String, dynamic>>>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        return AlertDialog(
          scrollable: true,
          title: const Text('Clinicians and routine schedules'),
          content: SizedBox(
            width: 720,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Every assignment and time is shown here. Changes apply to the child only after you save the enrollment form.',
                ),
                for (var i = 0; i < rows.length; i++) ...[
                  const Divider(height: 28),
                  DropdownButtonFormField<String>(
                    key: ValueKey('clinician/$i/${rows[i]['therapist_id']}'),
                    initialValue:
                        clinicians.any(
                          (user) => user.id == rows[i]['therapist_id'],
                        )
                        ? rows[i]['therapist_id'] as String
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Assigned clinician',
                    ),
                    items: clinicians
                        .map(
                          (user) => DropdownMenuItem(
                            value: user.id,
                            child: Text(user.name),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        update(() => rows[i]['therapist_id'] = value),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: ValueKey('therapy/$i/${rows[i]['therapy_type']}'),
                    initialValue: rows[i]['therapy_type'] as String,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Therapy'),
                    items: therapyLabels.entries
                        .map(
                          (entry) => DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.value),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        update(() => rows[i]['therapy_type'] = value),
                  ),
                  for (
                    var j = 0;
                    j < (rows[i]['schedule'] as List).length;
                    j++
                  ) ...[
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      key: ValueKey(
                        'mode/$i/$j/${rows[i]['schedule'][j]['enrollment_mode']}',
                      ),
                      initialValue:
                          rows[i]['schedule'][j]['enrollment_mode'] as String,
                      isExpanded: true,
                      itemHeight: null,
                      decoration: const InputDecoration(
                        labelText: 'Routine mode',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'offline',
                          child: Text('In-person / offline'),
                        ),
                        DropdownMenuItem(
                          value: 'online',
                          child: Text('Online / Google Meet'),
                        ),
                      ],
                      onChanged: (value) => update(
                        () => rows[i]['schedule'][j]['enrollment_mode'] = value,
                      ),
                    ),
                    SchedulePicker(
                      target: 'routine',
                      required: true,
                      dayLabels: const ['S', 'M', 'T', 'W', 'T', 'F', 'S'],
                      dayFullNames: const [
                        'Sunday',
                        'Monday',
                        'Tuesday',
                        'Wednesday',
                        'Thursday',
                        'Friday',
                        'Saturday',
                      ],
                      schedule: ScheduleEntry(
                        enrollmentMode:
                            rows[i]['schedule'][j]['enrollment_mode'] as String,
                        days: (rows[i]['schedule'][j]['days'] as List)
                            .cast<int>(),
                        fromTime: rows[i]['schedule'][j]['from_time'] as String,
                        toTime: rows[i]['schedule'][j]['to_time'] as String,
                      ),
                      onChanged: (days, from, to) => update(() {
                        rows[i]['schedule'][j]['days'] = days;
                        rows[i]['schedule'][j]['from_time'] = from;
                        rows[i]['schedule'][j]['to_time'] = to;
                      }),
                    ),
                    TextButton.icon(
                      onPressed: () => update(
                        () => (rows[i]['schedule'] as List).removeAt(j),
                      ),
                      icon: const Icon(Icons.remove_circle_outline),
                      label: const Text('Remove routine'),
                    ),
                  ],
                  TextButton.icon(
                    onPressed: () => update(
                      () => (rows[i]['schedule'] as List).add(blankSchedule()),
                    ),
                    icon: const Icon(Icons.add),
                    label: const Text('Add routine'),
                  ),
                  TextButton.icon(
                    onPressed: () => update(() => rows.removeAt(i)),
                    icon: const Icon(Icons.person_remove_outlined),
                    label: const Text('Remove clinician assignment'),
                  ),
                ],
                OutlinedButton.icon(
                  onPressed: clinicians.isEmpty
                      ? null
                      : () => update(
                          () => rows.add({
                            'therapist_id': clinicians.first.id,
                            'therapy_type': therapyLabels.keys.first,
                            'schedule': [blankSchedule()],
                          }),
                        ),
                  icon: const Icon(Icons.person_add_alt),
                  label: const Text('Add clinician assignment'),
                ),
                if (error != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final seen = <String>{};
                String? invalid;
                if (rows.isEmpty || rows.length > 30)
                  invalid = 'Keep between 1 and 30 clinician assignments.';
                for (final row in rows) {
                  if (!clinicians.any((user) => user.id == row['therapist_id']))
                    invalid =
                        'Choose an available clinician for every assignment.';
                  if (!seen.add(
                    '${row['therapist_id']}/${row['therapy_type']}',
                  ))
                    invalid =
                        'A clinician and therapy pair may appear only once; add its additional routines to the same assignment.';
                  final schedules = row['schedule'] as List;
                  if (schedules.isEmpty || schedules.length > 30)
                    invalid =
                        'Each assignment needs between 1 and 30 routines.';
                  for (final slot in schedules) {
                    if ((slot['days'] as List).isEmpty ||
                        (slot['from_time'] as String).compareTo(
                              slot['to_time'] as String,
                            ) >=
                            0)
                      invalid =
                          'Select routine days and an end time after the start time.';
                  }
                }
                if (invalid != null) {
                  update(() => error = invalid);
                  return;
                }
                Navigator.pop(context, rows);
              },
              child: const Text('Apply to form'),
            ),
          ],
        );
      },
    ),
  );
}
