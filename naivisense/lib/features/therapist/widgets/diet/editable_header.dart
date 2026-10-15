import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/editable_diet_plan.dart';

class EditableHeader extends StatefulWidget {
  const EditableHeader({super.key, required this.plan});

  final EditableDietPlanModel plan;

  @override
  State<EditableHeader> createState() => _EditableHeaderState();
}

class _EditableHeaderState extends State<EditableHeader> {
  late final TextEditingController _timezoneController;

  @override
  void initState() {
    super.initState();

    _timezoneController = TextEditingController(
      text: widget.plan.timezone ?? '',
    );
  }

  @override
  void dispose() {
    _timezoneController.dispose();
    super.dispose();
  }

  Future<void> _pickDate(BuildContext context, bool isStart) async {
    final current = isStart ? widget.plan.startDate : widget.plan.endDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

    if (picked == null) return;

    setState(() {
      if (isStart) {
        widget.plan.startDate = picked;
      } else {
        widget.plan.endDate = picked;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _pickDate(context, true),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.divider),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.calendar_today_outlined, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      DateFormat('dd MMM yyyy').format(widget.plan.startDate),
                      style: TextStyle(fontSize: r.sp(12)),
                    ),
                  ],
                ),
              ),
            ),

            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _pickDate(context, false),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.divider),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.event, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      DateFormat('dd MMM yyyy').format(widget.plan.endDate),
                      style: TextStyle(fontSize: r.sp(12)),
                    ),
                  ],
                ),
              ),
            ),

            SizedBox(
              width: 220,
              child: TextFormField(
                controller: _timezoneController,
                decoration: const InputDecoration(
                  labelText: 'Timezone',
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) {
                  widget.plan.timezone = value.trim().isEmpty
                      ? null
                      : value.trim();
                },
              ),
            ),
          ],
        ),

        r.gapH(2),

        Row(
          children: [
            const Text(
              "Active Plan",
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            Switch(
              value: widget.plan.isActive,
              onChanged: (value) {
                setState(() {
                  widget.plan.isActive = value;
                });
              },
            ),
          ],
        ),
      ],
    );
  }
}
