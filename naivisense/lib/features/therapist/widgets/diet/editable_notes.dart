import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/editable_diet_plan.dart';

class EditableNotes extends ConsumerStatefulWidget {
  const EditableNotes({super.key, required this.plan});

  final EditableDietPlanModel plan;

  @override
  ConsumerState<EditableNotes> createState() => _EditableNotesState();
}

class _EditableNotesState extends ConsumerState<EditableNotes> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();

    _controller = TextEditingController(text: widget.plan.description ?? "");
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.notes, color: AppColors.primaryBlue, size: r.icon(18)),
            r.gapW(8),
            Expanded(
              child: Text(
                "Therapist Notes",
                style: TextStyle(fontSize: r.sp(14), fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),

        r.gapH(1),

        TextField(
          controller: _controller,
          maxLines: 5,
          decoration: const InputDecoration(
            hintText: "Enter therapist notes...",
            border: OutlineInputBorder(),
          ),
          onChanged: (value) {
            widget.plan.description = value;
          },
        ),
      ],
    );
  }
}
