import 'package:flutter/material.dart';
import 'package:naivisense/features/center_head/widgets/chip_group.dart';
import 'package:naivisense/features/center_head/widgets/enrollment_section_card.dart';
import 'package:naivisense/features/center_head/widgets/form_label.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';

/// One `available_slots` entry (`EnrollTherapistSchema`: `{ day: 0-6,
/// from_time: "HH:mm", to_time: "HH:mm" }`, `day` 0 = Sunday, matching
/// `TherapistProfileModel`'s own convention). UI-draft only — never
/// serialized until submit, so it stays alongside the step that builds
/// it rather than in `data/models/`.
class TherapistSlotDraft {
  final int day;
  final String mode;
  final TimeOfDay fromTime;
  final TimeOfDay toTime;

  const TherapistSlotDraft({
    required this.day,
    this.mode = 'offline',
    required this.fromTime,
    required this.toTime,
  });

  TherapistSlotDraft copyWith({
    int? day,
    TimeOfDay? fromTime,
    TimeOfDay? toTime,
  }) {
    return TherapistSlotDraft(
      day: day ?? this.day,
      mode: mode,
      fromTime: fromTime ?? this.fromTime,
      toTime: toTime ?? this.toTime,
    );
  }

  /// `TimeOfDay` -> `"HH:mm"`, matching the schema's
  /// `/^\d{2}:\d{2}$/` requirement exactly.
  static String formatTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

/// Sunday-first, matching `TherapistProfileModel.available_slots[].day`
/// (0 = Sunday ... 6 = Saturday) — the index into this list IS the value
/// submitted, so it must not be reordered.
const List<String> kSlotDayNames = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];

/// New step, real backend field: `available_slots` — the current wizard
/// never collected this at all, even though `EnrollTherapistSchema`
/// requires at least one entry and `sessions.service.ts`'s actual
/// booking check reads it directly. `available_days` (simple day-name
/// list) is a separate, already-working, optional field — kept as-is
/// alongside the new slot builder, not replaced by it: they answer
/// different questions ("which days, roughly" vs. "which exact hours").
class Step4Availability extends StatelessWidget {
  final List<String> dayOptions;
  final Set<String> availableDays;
  final ValueChanged<String> onDayTap;

  final List<TherapistSlotDraft> slots;
  final VoidCallback onAddSlot;
  final ValueChanged<int> onRemoveSlot;
  final void Function(int index, int day) onSlotDayChanged;
  final void Function(int index, TimeOfDay time) onSlotFromTimeChanged;
  final void Function(int index, TimeOfDay time) onSlotToTimeChanged;
  final String? slotsError;

  final List<String> modeOptions;
  final Set<String> sessionModes;
  final ValueChanged<String> onModeTap;

  final double sessionDuration;
  final ValueChanged<double> onDurationChanged;

  const Step4Availability({
    super.key,
    required this.dayOptions,
    required this.availableDays,
    required this.onDayTap,
    required this.slots,
    required this.onAddSlot,
    required this.onRemoveSlot,
    required this.onSlotDayChanged,
    required this.onSlotFromTimeChanged,
    required this.onSlotToTimeChanged,
    this.slotsError,
    required this.modeOptions,
    required this.sessionModes,
    required this.onModeTap,
    required this.sessionDuration,
    required this.onDurationChanged,
  });

  Future<void> _pickTime(
    BuildContext context,
    TimeOfDay initial,
    ValueChanged<TimeOfDay> onPicked,
  ) async {
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) onPicked(picked);
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return EnrollmentSectionCard(
      title: 'Weekly Availability',
      icon: Icons.schedule_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const FormLabel(text: 'Available Days'),
          r.gapH(8, tablet: 10, desktop: 12),
          ChipGroup(
            options: dayOptions,
            selected: availableDays,
            onTap: onDayTap,
          ),

          r.gapH(22, tablet: 24, desktop: 26),

          FormLabel(
            text:
                'Time Slots * (at least one — this is what sessions get booked against)',
          ),
          r.gapH(10, tablet: 12, desktop: 14),

          for (var i = 0; i < slots.length; i++) ...[
            _SlotRow(
              slot: slots[i],
              onDayChanged: (day) => onSlotDayChanged(i, day),
              onFromTap: () => _pickTime(
                context,
                slots[i].fromTime,
                (t) => onSlotFromTimeChanged(i, t),
              ),
              onToTap: () => _pickTime(
                context,
                slots[i].toTime,
                (t) => onSlotToTimeChanged(i, t),
              ),
              onRemove: slots.length > 1 ? () => onRemoveSlot(i) : null,
            ),
            r.gapH(8, tablet: 10, desktop: 12),
          ],

          if (slotsError != null) ...[
            Text(
              slotsError!,
              style: TextStyle(
                color: AppColors.softCoral,
                fontSize: r.sp(12, tablet: 12.5, desktop: 13),
              ),
            ),
            r.gapH(8, tablet: 10, desktop: 12),
          ],

          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: onAddSlot,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: r.w(14, tablet: 16, desktop: 18),
                  vertical: r.h(10, tablet: 11, desktop: 12),
                ),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: AppColors.primaryBlue,
                    width: 1.5,
                    style: BorderStyle.solid,
                  ),
                  borderRadius: r.borderRadius(10, tablet: 11, desktop: 12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.add,
                      color: AppColors.primaryBlue,
                      size: r.icon(16, tablet: 17, desktop: 18),
                    ),
                    r.gapW(6, tablet: 7, desktop: 8),
                    Text(
                      'Add a time slot',
                      style: TextStyle(
                        color: AppColors.primaryBlue,
                        fontWeight: FontWeight.w600,
                        fontSize: r.sp(13, tablet: 13.5, desktop: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          r.gapH(22, tablet: 24, desktop: 26),

          const FormLabel(text: 'Session Modes'),
          r.gapH(8, tablet: 10, desktop: 12),
          ChipGroup(
            options: modeOptions,
            selected: sessionModes,
            onTap: onModeTap,
          ),

          r.gapH(22, tablet: 24, desktop: 26),

          FormLabel(
            text: 'Session Duration: ${sessionDuration.round()} minutes',
          ),
          Slider(
            value: sessionDuration,
            min: 15,
            max: 120,
            divisions: 21,
            activeColor: AppColors.primaryBlue,
            onChanged: onDurationChanged,
          ),
        ],
      ),
    );
  }
}

class _SlotRow extends StatelessWidget {
  final TherapistSlotDraft slot;
  final ValueChanged<int> onDayChanged;
  final VoidCallback onFromTap;
  final VoidCallback onToTap;
  final VoidCallback? onRemove;

  const _SlotRow({
    required this.slot,
    required this.onDayChanged,
    required this.onFromTap,
    required this.onToTap,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final dayBadge = PopupMenuButton<int>(
      initialValue: slot.day,
      onSelected: onDayChanged,
      itemBuilder: (context) => [
        for (var d = 0; d < kSlotDayNames.length; d++)
          PopupMenuItem(value: d, child: Text(kSlotDayNames[d])),
      ],
      child: Container(
        width: r.w(52, tablet: 68, desktop: 72),
        padding: r.symmetricPadding(horizontal: 6, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.primaryBlue.withValues(alpha: .10),
          borderRadius: r.borderRadius(9, tablet: 10, desktop: 10),
        ),
        child: Text(
          kSlotDayNames[slot.day].substring(0, 3).toUpperCase(),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.primaryBlue,
            fontWeight: FontWeight.w700,
            fontSize: r.sp(11, tablet: 12, desktop: 12),
          ),
        ),
      ),
    );

    final removeButton = onRemove == null
        ? null
        : IconButton(
            onPressed: onRemove,
            icon: Icon(Icons.close, size: r.icon(16, tablet: 18, desktop: 18)),
            color: AppColors.softCoral,
            tooltip: 'Remove slot',
            padding: EdgeInsets.zero,
            constraints: BoxConstraints(
              minWidth: r.w(28, tablet: 32, desktop: 32),
              minHeight: r.w(28, tablet: 32, desktop: 32),
            ),
          );

    final timeRange = Row(
      children: [
        Expanded(
          child: _TimeField(
            label: TherapistSlotDraft.formatTime(slot.fromTime),
            onTap: onFromTap,
          ),
        ),
        Padding(
          padding: r.symmetricPadding(horizontal: 6, vertical: 0),
          child: Text(
            'to',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: r.sp(11.5, tablet: 12, desktop: 12),
            ),
          ),
        ),
        Expanded(
          child: _TimeField(
            label: TherapistSlotDraft.formatTime(slot.toTime),
            onTap: onToTap,
          ),
        ),
      ],
    );

    // Packing a day picker + 2 time fields + a remove button into one row
    // only has the width for it on tablet/desktop — on mobile the two
    // time fields need the row to themselves, so the day badge and
    // remove button move to their own row above.
    return Container(
      padding: r.symmetricPadding(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.divider),
        borderRadius: r.borderRadius(11, tablet: 12, desktop: 12),
      ),
      child: r.isMobile
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [dayBadge, const Spacer(), ?removeButton]),
                r.gapH(8),
                timeRange,
              ],
            )
          : Row(
              children: [
                dayBadge,
                r.gapW(12, tablet: 12, desktop: 12),
                Expanded(child: timeRange),
                if (removeButton != null) ...[
                  r.gapW(8, tablet: 8, desktop: 8),
                  removeButton,
                ],
              ],
            ),
    );
  }
}

/// No clock icon — a bordered box with centered, bold time text already
/// reads as a tappable field, and every pixel matters once 2 of these
/// sit side by side on a phone screen.
class _TimeField extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _TimeField({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: r.symmetricPadding(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: r.borderRadius(9, tablet: 10, desktop: 10),
            border: Border.all(color: AppColors.divider),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: r.sp(12.5, tablet: 13, desktop: 13.5),
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
