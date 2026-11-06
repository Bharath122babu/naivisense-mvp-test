import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../data/models/editable_home_plan.dart';

/// General-guidelines editor for Home Plan — same add/edit/delete shape
/// Diet Plan's own `EditableGeneralGuidelines`/`EditableDosDonts` already
/// established (title + description per item), adapted to Home Plan's own
/// `EditableHomeGuideline` type rather than cross-importing Diet's
/// private widget — editors stay per-feature in this codebase, only
/// read-only display components are shared across Parent/Therapist or
/// Home/Diet.
class EditableGuidelines extends StatefulWidget {
  const EditableGuidelines({super.key, required this.guidelines});

  final List<EditableHomeGuideline> guidelines;

  @override
  State<EditableGuidelines> createState() => _EditableGuidelinesState();
}

class _EditableGuidelinesState extends State<EditableGuidelines> {
  void _addGuideline() {
    setState(() {
      widget.guidelines.add(EditableHomeGuideline());
    });
  }

  void _removeGuideline(int index) {
    setState(() {
      widget.guidelines.removeAt(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.lightbulb_outline,
              color: AppColors.primaryBlue,
              size: r.icon(18),
            ),
            r.gapW(8),
            Expanded(
              child: Text(
                'General Guidelines',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: r.sp(14),
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: _addGuideline,
              icon: const Icon(Icons.add),
              label: const Text('Add'),
            ),
          ],
        ),

        r.gapH(10),

        ...List.generate(
          widget.guidelines.length,
          (index) => _GuidelineTile(
            key: ValueKey(identityHashCode(widget.guidelines[index])),
            guideline: widget.guidelines[index],
            onDelete: () => _removeGuideline(index),
          ),
        ),
      ],
    );
  }
}

class _GuidelineTile extends StatefulWidget {
  const _GuidelineTile({
    super.key,
    required this.guideline,
    required this.onDelete,
  });

  final EditableHomeGuideline guideline;
  final VoidCallback onDelete;

  @override
  State<_GuidelineTile> createState() => _GuidelineTileState();
}

class _GuidelineTileState extends State<_GuidelineTile> {
  late final TextEditingController _titleController = TextEditingController(
    text: widget.guideline.title,
  );
  late final TextEditingController _descriptionController =
      TextEditingController(text: widget.guideline.description);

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
      margin: EdgeInsets.only(bottom: r.h(10)),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.divider),
      ),
      child: Padding(
        padding: r.allPadding(12, tablet: 14, desktop: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Guideline',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: r.sp(13),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove guideline',
                  onPressed: widget.onDelete,
                  icon: const Icon(
                    Icons.delete_outline,
                    color: AppColors.softCoral,
                  ),
                ),
              ],
            ),
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(labelText: 'Title'),
              onChanged: (value) => widget.guideline.title = value,
            ),
            r.gapH(10),
            TextField(
              controller: _descriptionController,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Description'),
              onChanged: (value) => widget.guideline.description = value,
            ),
          ],
        ),
      ),
    );
  }
}
