import 'package:flutter/material.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/features/therapist/widgets/child/meta_chip.dart';

class HomeTaskCard extends StatelessWidget {
  const HomeTaskCard({super.key, required this.task});

  final HomePlanTask task;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade200),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(task.icon, style: const TextStyle(fontSize: 22)),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),

                if (task.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    task.description,
                    style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                  ),
                ],

                const SizedBox(height: 8),

                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    MetaChip(icon: Icons.access_time, text: task.timeOfDay),

                    if (task.scheduledTime != null &&
                        task.scheduledTime!.isNotEmpty)
                      MetaChip(icon: Icons.schedule, text: task.scheduledTime!),

                    MetaChip(
                      icon: Icons.timer_outlined,
                      text: '${task.durationMin} min',
                    ),

                    MetaChip(icon: Icons.repeat, text: task.frequency),

                    MetaChip(
                      icon: Icons.flag_outlined,
                      text: 'Target: ${task.targetCount}',
                    ),
                  ],
                ),

                if (task.daysOfWeek.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Days: ${task.daysOfWeek.map(_capitalize).join(', ')}',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],

                if (task.goals.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Goals',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                  const SizedBox(height: 3),
                  ...task.goals.map(
                    (goal) =>
                        Text('• $goal', style: const TextStyle(fontSize: 12)),
                  ),
                ],

                if (task.benefits.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Benefits',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                  const SizedBox(height: 3),
                  ...task.benefits.map(
                    (benefit) => Text(
                      '• $benefit',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],

                if (task.materials.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Materials',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    task.materials.join(', '),
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                  ),
                ],

                if (task.instructions.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Instructions',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                  const SizedBox(height: 3),
                  ...task.instructions.map(
                    (instruction) => Text(
                      '• $instruction',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],

                if (task.notes.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      task.notes,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _capitalize(String value) {
    if (value.isEmpty) return value;

    return value[0].toUpperCase() + value.substring(1);
  }
}
