import 'package:flutter/material.dart';

import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/editable_diet_plan.dart';

class EditableDosDonts extends StatefulWidget {
  const EditableDosDonts({super.key, required this.plan});

  final EditableDietPlanModel plan;

  @override
  State<EditableDosDonts> createState() => _EditableDosDontsState();
}

class _EditableDosDontsState extends State<EditableDosDonts> {
  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _GuidelineEditor(
          title: "Do's",
          icon: Icons.check_circle_outline,
          color: Colors.green,
          guidelines: widget.plan.dos,
          onChanged: () => setState(() {}),
        ),

        r.gapH(3),

        _GuidelineEditor(
          title: "Don'ts",
          icon: Icons.cancel_outlined,
          color: Colors.red,
          guidelines: widget.plan.donts,
          onChanged: () => setState(() {}),
        ),
      ],
    );
  }
}

class _GuidelineEditor extends StatelessWidget {
  const _GuidelineEditor({
    required this.title,
    required this.icon,
    required this.color,
    required this.guidelines,
    required this.onChanged,
  });

  final String title;
  final IconData icon;
  final Color color;
  final List<EditableGuideline> guidelines;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: color),

            r.gapW(8),

            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: r.sp(15),
                ),
              ),
            ),

            FilledButton.icon(
              onPressed: () {
                guidelines.add(EditableGuideline());

                onChanged();
              },
              icon: const Icon(Icons.add),
              label: const Text("Add"),
            ),
          ],
        ),

        r.gapH(1.5),

        ...List.generate(
          guidelines.length,
          (index) => Padding(
            padding: EdgeInsets.only(bottom: r.h(2)),
            child: _GuidelineTile(
              guideline: guidelines[index],
              color: color,
              onDelete: () {
                guidelines.removeAt(index);
                onChanged();
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _GuidelineTile extends StatefulWidget {
  const _GuidelineTile({
    required this.guideline,
    required this.color,
    required this.onDelete,
  });

  final EditableGuideline guideline;
  final Color color;
  final VoidCallback onDelete;

  @override
  State<_GuidelineTile> createState() => _GuidelineTileState();
}

class _GuidelineTileState extends State<_GuidelineTile> {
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
      elevation: 0,
      child: Padding(
        padding: EdgeInsets.all(r.w(3)),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    "Item",
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: r.sp(13),
                    ),
                  ),
                ),

                IconButton(
                  tooltip: 'Remove item',
                  onPressed: widget.onDelete,
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                ),
              ],
            ),

            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: "Title",
                border: OutlineInputBorder(),
              ),
              onChanged: (value) {
                widget.guideline.title = value;
              },
            ),

            SizedBox(height: r.h(1.5)),

            TextField(
              controller: _descriptionController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: "Description",
                border: OutlineInputBorder(),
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
