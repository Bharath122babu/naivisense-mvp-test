import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/editable_diet_plan.dart';

class EditableGeneralGuidelines extends ConsumerStatefulWidget {
  const EditableGeneralGuidelines({super.key, required this.plan});

  final EditableDietPlanModel plan;

  @override
  ConsumerState<EditableGeneralGuidelines> createState() =>
      _EditableGeneralGuidelinesState();
}

class _EditableGeneralGuidelinesState
    extends ConsumerState<EditableGeneralGuidelines> {
  late List<TextEditingController> _titleControllers;
  late List<TextEditingController> _descriptionControllers;

  @override
  void initState() {
    super.initState();

    _titleControllers = widget.plan.generalGuidelines
        .map((e) => TextEditingController(text: e.title))
        .toList();

    _descriptionControllers = widget.plan.generalGuidelines
        .map((e) => TextEditingController(text: e.description))
        .toList();
  }

  @override
  void dispose() {
    for (final c in _titleControllers) {
      c.dispose();
    }

    for (final c in _descriptionControllers) {
      c.dispose();
    }

    super.dispose();
  }

  void _addGuideline() {
    setState(() {
      widget.plan.generalGuidelines.add(EditableGuideline());

      _titleControllers.add(TextEditingController());

      _descriptionControllers.add(TextEditingController());
    });
  }

  void _removeGuideline(int index) {
    setState(() {
      widget.plan.generalGuidelines.removeAt(index);

      _titleControllers[index].dispose();
      _descriptionControllers[index].dispose();

      _titleControllers.removeAt(index);
      _descriptionControllers.removeAt(index);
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
                "General Guidelines",
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: r.sp(14),
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: _addGuideline,
              icon: const Icon(Icons.add),
              label: const Text("Add"),
            ),
          ],
        ),

        r.gapH(1.5),

        ...List.generate(widget.plan.generalGuidelines.length, (index) {
          return Card(
            margin: EdgeInsets.only(bottom: r.h(2)),
            child: Padding(
              padding: EdgeInsets.all(r.w(3)),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          "Guideline ${index + 1}",
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: r.sp(13),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove guideline',
                        onPressed: () => _removeGuideline(index),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.red,
                        ),
                      ),
                    ],
                  ),

                  TextField(
                    controller: _titleControllers[index],
                    decoration: const InputDecoration(labelText: "Title"),
                    onChanged: (value) {
                      widget.plan.generalGuidelines[index].title = value;
                    },
                  ),

                  SizedBox(height: r.h(1.5)),

                  TextField(
                    controller: _descriptionControllers[index],
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: "Description"),
                    onChanged: (value) {
                      widget.plan.generalGuidelines[index].description = value;
                    },
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}
