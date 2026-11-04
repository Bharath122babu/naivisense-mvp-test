import 'package:flutter/material.dart';
import 'package:naivisense/core/utils/string_utils.dart';
import 'package:naivisense/data/models/editable_home_plan.dart';
import 'package:naivisense/features/therapist/widgets/home/string_list_editor.dart';

class EditableTaskCard extends StatefulWidget {
  const EditableTaskCard({
    super.key,
    required this.task,
    required this.onDelete,
  });

  final EditableHomeTask task;
  final VoidCallback onDelete;

  @override
  State<EditableTaskCard> createState() => _EditableTaskCardState();
}

class _EditableTaskCardState extends State<EditableTaskCard> {
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _scheduledTimeController;
  late final TextEditingController _durationController;
  late final TextEditingController _targetController;
  late final TextEditingController _notesController;

  final timeOfDayOptions = const ['morning', 'afternoon', 'evening'];

  final frequencyOptions = const ['daily', 'weekly'];

  final daysOfWeekOptions = const [
    'monday',
    'tuesday',
    'wednesday',
    'thursday',
    'friday',
    'saturday',
    'sunday',
  ];

  @override
  void initState() {
    super.initState();

    _titleController = TextEditingController(text: widget.task.title);

    _descriptionController = TextEditingController(
      text: widget.task.description,
    );

    _scheduledTimeController = TextEditingController(
      text: widget.task.scheduledTime ?? '',
    );

    _durationController = TextEditingController(
      text: widget.task.durationMin.toString(),
    );

    _targetController = TextEditingController(
      text: widget.task.targetCount.toString(),
    );

    _notesController = TextEditingController(text: widget.task.notes);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _scheduledTimeController.dispose();
    _durationController.dispose();
    _targetController.dispose();
    _notesController.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Task',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove task',
                  onPressed: widget.onDelete,
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                ),
              ],
            ),

            const SizedBox(height: 10),

            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Title',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) {
                widget.task.title = value;
              },
            ),

            const SizedBox(height: 12),

            TextField(
              controller: _descriptionController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Description',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) {
                widget.task.description = value;
              },
            ),

            const SizedBox(height: 12),

            TextField(
              controller: _scheduledTimeController,
              decoration: const InputDecoration(
                labelText: 'Scheduled Time',
                hintText: 'Example: 8:30 AM',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) {
                widget.task.scheduledTime = value.trim().isEmpty
                    ? null
                    : value.trim();
              },
            ),

            const SizedBox(height: 12),

            DropdownButtonFormField<String>(
              isExpanded: true,
              itemHeight: null,
              initialValue: timeOfDayOptions.contains(widget.task.timeOfDay)
                  ? widget.task.timeOfDay
                  : 'morning',
              decoration: const InputDecoration(
                labelText: 'Time of Day',
                border: OutlineInputBorder(),
              ),
              items: timeOfDayOptions
                  .map(
                    (value) => DropdownMenuItem<String>(
                      value: value,
                      child: Text(
                        toTitleCase(value),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value == null) return;

                setState(() {
                  widget.task.timeOfDay = value;
                });
              },
            ),

            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _durationController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Duration (minutes)',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) {
                      widget.task.durationMin = int.tryParse(value) ?? 0;
                    },
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: TextField(
                    controller: _targetController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Target Count',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) {
                      widget.task.targetCount = int.tryParse(value) ?? 0;
                    },
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            DropdownButtonFormField<String>(
              isExpanded: true,
              itemHeight: null,
              initialValue: frequencyOptions.contains(widget.task.frequency)
                  ? widget.task.frequency
                  : 'daily',
              decoration: const InputDecoration(
                labelText: 'Frequency',
                border: OutlineInputBorder(),
              ),
              items: frequencyOptions
                  .map(
                    (value) => DropdownMenuItem<String>(
                      value: value,
                      child: Text(
                        toTitleCase(value),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value == null) return;

                setState(() {
                  widget.task.frequency = value;

                  if (value == 'daily') {
                    widget.task.daysOfWeek.clear();
                  }
                });
              },
            ),

            if (widget.task.frequency == 'weekly') ...[
              const SizedBox(height: 14),

              const Text(
                'Days of Week',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),

              const SizedBox(height: 8),

              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: daysOfWeekOptions.map((day) {
                  final selected = widget.task.daysOfWeek.contains(day);

                  return FilterChip(
                    label: Text(toTitleCase(day)),
                    selected: selected,
                    onSelected: (value) {
                      setState(() {
                        if (value) {
                          if (!widget.task.daysOfWeek.contains(day)) {
                            widget.task.daysOfWeek.add(day);
                          }
                        } else {
                          widget.task.daysOfWeek.remove(day);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
            ],

            const SizedBox(height: 14),

            StringListEditor(
              title: 'Goals',
              values: widget.task.goals,
              hintText: 'Add a goal',
            ),

            const SizedBox(height: 14),

            StringListEditor(
              title: 'Benefits',
              values: widget.task.benefits,
              hintText: 'Add a benefit',
            ),

            const SizedBox(height: 14),

            StringListEditor(
              title: 'Materials',
              values: widget.task.materials,
              hintText: 'Add required material',
            ),

            const SizedBox(height: 14),

            StringListEditor(
              title: 'Instructions',
              values: widget.task.instructions,
              hintText: 'Add an instruction',
            ),

            const SizedBox(height: 14),

            TextField(
              controller: _notesController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Notes',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) {
                widget.task.notes = value;
              },
            ),
          ],
        ),
      ),
    );
  }
}
