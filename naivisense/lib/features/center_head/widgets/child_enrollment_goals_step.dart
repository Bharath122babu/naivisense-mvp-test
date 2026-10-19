import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/schedule_entry.dart';
import 'package:naivisense/features/center_head/providers/enrollment_provider.dart';
import 'package:naivisense/features/center_head/widgets/enrollment_section_card.dart';
import 'package:naivisense/features/center_head/widgets/field_label.dart';
import 'package:naivisense/features/center_head/widgets/horizontal_options.dart';
import 'package:naivisense/features/center_head/widgets/schedule_picker.dart';
import 'package:naivisense/features/center_head/widgets/section_title.dart';
import 'package:naivisense/features/center_head/widgets/selectable_card_group.dart';
import 'package:naivisense/features/center_head/widgets/therapist_dropdown.dart';

class ChildEnrollmentGoalsStep extends ConsumerWidget {
  final Set<String> therapyTargets;
  final List<String> therapyTargetOpts;
  final Map<String, String> therapyTypeMap;
  final Map<String, String?> therapistAssignments;
  final Map<String, ScheduleEntry?> therapistSchedules;
  final Set<String> goalPriorities;
  final List<String> goalOpts;
  final double timeline;
  final TextEditingController consentByCtr;
  final bool consentGiven;
  final bool allowExternalAi;

  final ValueChanged<String> onTherapyTargetToggled;
  final void Function(String target, String? therapistId) onTherapistChanged;
  final void Function(
    String target,
    List<String> days,
    String? fromTime,
    String? toTime,
  ) onScheduleChanged;
  final void Function(String target, String mode) onEnrollmentModeChanged;
  final ValueChanged<String> onGoalPriorityToggled;
  final ValueChanged<double> onTimelineChanged;
  final ValueChanged<String?> onConsentByChanged;
  final ValueChanged<bool?> onConsentGivenChanged;
  final ValueChanged<bool?> onAllowExternalAiChanged;

  const ChildEnrollmentGoalsStep({
    super.key,
    required this.therapyTargets,
    required this.therapyTargetOpts,
    required this.therapyTypeMap,
    required this.therapistAssignments,
    required this.therapistSchedules,
    required this.goalPriorities,
    required this.goalOpts,
    required this.timeline,
    required this.consentByCtr,
    required this.consentGiven,
    required this.allowExternalAi,
    required this.onTherapyTargetToggled,
    required this.onTherapistChanged,
    required this.onScheduleChanged,
    required this.onEnrollmentModeChanged,
    required this.onGoalPriorityToggled,
    required this.onTimelineChanged,
    required this.onConsentByChanged,
    required this.onConsentGivenChanged,
    required this.onAllowExternalAiChanged,
  });

  static const _dayLabels = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
  static const _dayFullNames = [
    'Sun',
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
  ];

  List<String> get _assignableTherapyTargets =>
      therapyTargets.where(therapyTypeMap.containsKey).toList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ui = Responsive(context);
    final therapists = ref.watch(therapistsProvider);
    final gap = ui.sh(ui.isMobile ? 14 : 18);

    return EnrollmentSectionCard(
      title: 'Goals, Targets & Consent',
      icon: Icons.flag_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const FieldLabel(text: 'Therapy Focus Areas *'),
          SizedBox(height: ui.sh(8)),
          SelectableCardGroup(
            options: therapyTargetOpts,
            selected: therapyTargets,
            validator: therapyTargets.isEmpty
                ? 'Select at least one therapy focus area'
                : null,
            onTap: onTherapyTargetToggled,
          ),
          SizedBox(height: gap),
          if (_assignableTherapyTargets.isNotEmpty) ...[
            const SectionTitle(
              text: 'Assign Therapists',
              icon: Icons.psychology_outlined,
            ),
            SizedBox(height: gap),
            therapists.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text(
                'Failed to load therapists: $e',
                style: TextStyle(
                  color: AppColors.softCoral,
                  fontSize: ui.ssp(13),
                ),
              ),
              data: (list) => Column(
                children: _assignableTherapyTargets.map((target) {
                  final sched = therapistSchedules[target];

                  return Container(
                    margin: EdgeInsets.only(bottom: gap),
                    padding: EdgeInsets.all(ui.sw(12)),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(ui.sRadius(6)),
                      border: Border.all(color: AppColors.divider),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ui.isMobile
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    target,
                                    style: TextStyle(
                                      fontSize: ui.ssp(14),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  SizedBox(height: ui.sh(10)),
                                  TherapistDropdown(
                                    therapists: list,
                                    value: therapistAssignments[target],
                                    onChanged: (value) =>
                                        onTherapistChanged(target, value),
                                  ),
                                ],
                              )
                            : Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 220,
                                    child: Text(
                                      target,
                                      style: TextStyle(
                                        fontSize: ui.ssp(14),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: gap),
                                  Expanded(
                                    child: TherapistDropdown(
                                      therapists: list,
                                      value: therapistAssignments[target],
                                      onChanged: (value) =>
                                          onTherapistChanged(target, value),
                                    ),
                                  ),
                                ],
                              ),
                        if (therapistAssignments[target] != null) ...[
                          SizedBox(height: gap),
                          SchedulePicker(
                            target: target,
                            schedule: sched,
                            required: therapistAssignments[target] != null,
                            dayLabels: _dayLabels,
                            dayFullNames: _dayFullNames,
                            onChanged: (days, fromTime, toTime) =>
                                onScheduleChanged(
                                  target,
                                  days,
                                  fromTime,
                                  toTime,
                                ),
                          ),
                          SizedBox(height: gap),
                          DropdownButtonFormField<String>(
                            value: sched?.enrollmentMode ?? 'offline',
                            decoration: InputDecoration(
                              labelText: 'Enrollment Mode',
                              prefixIcon: const Icon(
                                Icons.video_settings_outlined,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  ui.sRadius(6),
                                ),
                              ),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'offline',
                                child: Text('Offline'),
                              ),
                              DropdownMenuItem(
                                value: 'online',
                                child: Text('Online'),
                              ),
                            ],
                            onChanged: (value) {
                              if (value == null) return;
                              onEnrollmentModeChanged(target, value);
                            },
                          ),
                        ],
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
            SizedBox(height: gap),
          ],
          FormField<bool>(
            validator: (_) {
              final available = therapists.asData?.value;
              if (therapists.isLoading) return 'Wait for therapists to load';
              if (available == null) return 'Load therapists before submitting';
              if (!therapistAssignments.entries.any(
                (entry) =>
                    therapyTypeMap.containsKey(entry.key) &&
                    available.any((u) => u.id == entry.value),
              )) {
                return 'Assign at least one therapist to a therapy focus area';
              }
              return null;
            },
            builder: (field) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (field.hasError)
                  Text(
                    field.errorText!,
                    style: const TextStyle(color: AppColors.softCoral),
                  ),
                if (therapists.hasError)
                  TextButton(
                    onPressed: () => ref.invalidate(therapistsProvider),
                    child: const Text('Retry therapists'),
                  ),
                if (therapists.asData?.value.isEmpty == true)
                  const Text('Enroll a therapist before enrolling a child.'),
              ],
            ),
          ),
          const FieldLabel(text: 'Top Priority Goals (Maximum 3)'),
          SizedBox(height: ui.sh(8)),
          SelectableCardGroup(
            options: goalOpts,
            selected: goalPriorities,
            validator: goalPriorities.isEmpty
                ? 'Select at least one goal'
                : null,
            onTap: onGoalPriorityToggled,
          ),
          SizedBox(height: gap),
          HorizontalOptions(
            title: 'Expected Therapy Timeline',
            icon: Icons.schedule_outlined,
            children: [
              SizedBox(
                width: ui.isMobile ? double.infinity : 420,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${timeline.round()} months',
                      style: TextStyle(
                        fontSize: ui.ssp(14),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Slider(
                      value: timeline,
                      min: 1,
                      max: 24,
                      divisions: 23,
                      activeColor: AppColors.primaryBlue,
                      onChanged: onTimelineChanged,
                    ),
                  ],
                ),
              ),
            ],
          ),
          Divider(height: ui.sh(24)),
          SizedBox(height: gap),
          HorizontalOptions(
            title: 'Consent Information',
            icon: Icons.verified_user_outlined,
            children: [
              SizedBox(
                width: ui.isMobile ? double.infinity : 320,
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: consentByCtr.text.isEmpty
                      ? null
                      : consentByCtr.text,
                  decoration: InputDecoration(
                    labelText: 'Consent Given By *',
                    prefixIcon: const Icon(Icons.person_outline),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(ui.sRadius(6)),
                    ),
                  ),
                  hint: const Text('Select'),
                  items: [
                    if (consentByCtr.text.isNotEmpty &&
                        !const [
                          'Mother',
                          'Father',
                          'Guardian',
                          'Grandparent',
                          'Other',
                        ].contains(consentByCtr.text))
                      DropdownMenuItem(
                        value: consentByCtr.text,
                        child: Text(consentByCtr.text),
                      ),
                    const DropdownMenuItem(
                      value: 'Mother',
                      child: Text('Mother'),
                    ),
                    const DropdownMenuItem(value: 'Father', child: Text('Father')),
                    const DropdownMenuItem(
                      value: 'Guardian',
                      child: Text('Guardian'),
                    ),
                    const DropdownMenuItem(
                      value: 'Grandparent',
                      child: Text('Grandparent'),
                    ),
                    const DropdownMenuItem(value: 'Other', child: Text('Other')),
                  ],
                  onChanged: onConsentByChanged,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please select who gave consent';
                    }
                    return null;
                  },
                ),
              ),
            ],
          ),
          Material(
            color: AppColors.surface,
            child: CheckboxListTile(
              value: consentGiven,
              contentPadding: EdgeInsets.zero,
              activeColor: AppColors.primaryBlue,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                'I confirm that informed consent has been obtained.',
                style: TextStyle(
                  fontSize: ui.ssp(13),
                  fontWeight: FontWeight.w500,
                ),
              ),
              onChanged: onConsentGivenChanged,
            ),
          ),
          Material(
            color: AppColors.surface,
            child: CheckboxListTile(
              value: allowExternalAi,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text(
                'Guardian allows child information to be sent to the external AI provider for plan assistance (optional).',
              ),
              onChanged: onAllowExternalAiChanged,
            ),
          ),
          if (!consentGiven)
            Padding(
              padding: EdgeInsets.only(left: ui.sw(12)),
              child: Text(
                'Consent is required before enrollment.',
                style: TextStyle(
                  color: AppColors.softCoral,
                  fontSize: ui.ssp(12),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
