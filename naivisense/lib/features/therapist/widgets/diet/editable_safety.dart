import 'package:flutter/material.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../data/models/editable_diet_plan.dart';

class EditableSafety extends StatefulWidget {
  const EditableSafety({super.key, required this.plan});

  final EditableDietPlanModel plan;

  @override
  State<EditableSafety> createState() => _EditableSafetyState();
}

class _EditableSafetyState extends State<EditableSafety> {
  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.health_and_safety_outlined,
              color: Colors.orange,
              size: r.icon(20),
            ),
            r.gapW(8),
            Expanded(
              child: Text(
                "Safety Instructions",
                style: TextStyle(
                  fontSize: r.sp(16),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),

        r.gapH(2),

        ...List.generate(widget.plan.safety.length, (index) {
          return _SafetyCard(
            key: ValueKey(index),
            guideline: widget.plan.safety[index],
            onDelete: () {
              setState(() {
                widget.plan.safety.removeAt(index);
              });
            },
          );
        }),

        r.gapH(1),

        OutlinedButton.icon(
          onPressed: () {
            setState(() {
              widget.plan.safety.add(EditableGuideline());
            });
          },
          icon: const Icon(Icons.add),
          label: const Text("Add Safety Instruction"),
        ),
      ],
    );
  }
}

class _SafetyCard extends StatefulWidget {
  const _SafetyCard({
    super.key,
    required this.guideline,
    required this.onDelete,
  });

  final EditableGuideline guideline;
  final VoidCallback onDelete;

  @override
  State<_SafetyCard> createState() => _SafetyCardState();
}

class _SafetyCardState extends State<_SafetyCard> {
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;

  @override
  void initState() {
    super.initState();

    _titleController = TextEditingController(text: widget.guideline.title);

    _descriptionController = TextEditingController(
      text: widget.guideline.description,
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Card(
      margin: EdgeInsets.only(bottom: r.h(2)),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.orange.withValues(alpha: .25)),
      ),
      child: Padding(
        padding: EdgeInsets.all(r.w(3)),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    "Safety ${widget.guideline.title.isEmpty ? "" : "- ${widget.guideline.title}"}",
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: r.sp(14),
                    ),
                  ),
                ),

                IconButton(
                  tooltip: 'Remove safety instruction',
                  onPressed: widget.onDelete,
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                ),
              ],
            ),

            TextFormField(
              controller: _titleController,
              decoration: const InputDecoration(labelText: "Title"),
              onChanged: (value) {
                widget.guideline.title = value;
              },
            ),

            SizedBox(height: r.h(1.5)),

            TextFormField(
              controller: _descriptionController,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: "Description",
                alignLabelWithHint: true,
              ),
              onChanged: (value) {
                widget.guideline.description = value;
              },
            ),
          ],
        ),
      ),
    );
  }
}
