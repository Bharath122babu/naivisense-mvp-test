import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/features/therapist/widgets/child/section_title.dart';
import 'package:naivisense/features/therapist/widgets/child_dropdown.dart';
import 'package:naivisense/features/therapist/widgets/date_time_selector.dart';
import 'package:naivisense/features/therapist/widgets/duration_selector.dart';
import 'package:naivisense/features/therapist/widgets/session_mode_selector.dart';
import 'package:naivisense/features/therapist/widgets/session_type_selector.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/child.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_toast.dart';
import '../providers/therapist_provider.dart';

class CreateSessionScreen extends ConsumerStatefulWidget {
  final ChildModel? preselectedChild;
  const CreateSessionScreen({super.key, this.preselectedChild});

  @override
  ConsumerState<CreateSessionScreen> createState() =>
      _CreateSessionScreenState();
}

class _CreateSessionScreenState extends ConsumerState<CreateSessionScreen> {
  final _formKey = GlobalKey<FormState>();

  String? _childId;
  String _type = 'speech';
  String _mode = 'offline';
  int _durationMin = 45;
  final DateTime initial = DateTime.now().add(const Duration(hours: 1));

  late DateTime _date;
  late TimeOfDay _time;

  @override
  void initState() {
    super.initState();

    _childId = widget.preselectedChild?.id;

    _date = initial;
    _time = TimeOfDay.fromDateTime(initial);
  }

  static const _sessionTypes = [
    {
      'key': 'speech',
      'label': 'Speech Therapy',
      'icon': Icons.record_voice_over_outlined,
    },
    {
      'key': 'ot',
      'label': 'Occupational Therapy',
      'icon': Icons.handshake_outlined,
    },
    {
      'key': 'behavior',
      'label': 'Behavioral Therapy',
      'icon': Icons.psychology_outlined,
    },
    {
      'key': 'special_ed',
      'label': 'Special Education',
      'icon': Icons.school_outlined,
    },
    {
      'key': 'physical',
      'label': 'Physical Therapy',
      'icon': Icons.fitness_center_outlined,
    },
    {
      'key': 'social_skills',
      'label': 'Social Skills',
      'icon': Icons.groups_outlined,
    },
    {
      'key': 'sensory_integration',
      'label': 'Sensory Integration',
      'icon': Icons.spa_outlined,
    },
    {'key': 'aba', 'label': 'ABA', 'icon': Icons.auto_awesome_outlined},
  ];

  static const _durations = [15, 30, 45, 60, 90];

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null && mounted) setState(() => _time = picked);
  }

  DateTime get _scheduledAt {
    return DateTime(
      _date.year,
      _date.month,
      _date.day,
      _time.hour,
      _time.minute,
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final payload = {
      'child_id': _childId,
      'type': _type,
      'mode': _mode,
      'duration_min': _durationMin,
      'scheduled_at': _scheduledAt.toUtc().toIso8601String(),
    };
    if (_scheduledAt.isBefore(DateTime.now())) {
      AppToast.showError(context, 'Please select a future date and time.');
      return;
    }

    final ok = await ref.read(createSessionProvider.notifier).submit(payload);
    if (ok && mounted) {
      Navigator.pop(context, true);
    }
  }

  /// Same 5 fields, same validators/state — just grouped into cards
  /// (`ProfileCard`, the same card idiom used across the Therapist child
  /// profile) instead of a bare `SectionTitle` heading per group.
  ///
  /// Desktop: two purpose-grouped rows — row 1 is "who / when / how"
  /// (Select Child, Date & Time, Session Mode), row 2 is "what kind, how
  /// long" (Session Type, Duration). Tablet: a 2-column grid (same field
  /// order), with the odd fifth field (Duration) spanning full width on
  /// its own trailing row. Mobile: single column, original field order.
  Widget _buildFormSections(Responsive responsive) {
    final children = ref.watch(therapistChildrenProvider);

    final selectChild = ProfileCard(
      title: 'Select Child',
      icon: Icons.child_care_outlined,
      child: ChildDropdown(
        children: children,
        selectedChildId: _childId,
        onChanged: (value) => setState(() => _childId = value),
        onRetry: () => ref.invalidate(therapistChildrenProvider),
      ),
    );

    final sessionType = ProfileCard(
      title: 'Session Type',
      icon: Icons.category_outlined,
      child: SessionTypeSelector(
        sessionTypes: _sessionTypes,
        selectedType: _type,
        onSelected: (value) => setState(() => _type = value),
      ),
    );

    final sessionMode = ProfileCard(
      title: 'Session Mode',
      icon: Icons.videocam_outlined,
      child: SessionModeSelector(
        selectedMode: _mode,
        onSelected: (value) => setState(() => _mode = value),
      ),
    );

    final dateTime = ProfileCard(
      title: 'Date & Time',
      icon: Icons.schedule_outlined,
      child: DateTimeSelector(
        date: _date,
        time: _time,
        onDateTap: _pickDate,
        onTimeTap: _pickTime,
      ),
    );

    final duration = ProfileCard(
      title: 'Duration',
      icon: Icons.timelapse_outlined,
      child: DurationSelector(
        durations: _durations,
        selectedDuration: _durationMin,
        onSelected: (value) => setState(() => _durationMin = value),
      ),
    );

    final gap = responsive.gapH(16, tablet: 20, desktop: 24);
    final rowGap = responsive.gapW(16, tablet: 20, desktop: 24);

    if (responsive.isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          selectChild,
          gap,
          sessionType,
          gap,
          dateTime,
          gap,
          duration,
          gap,
          sessionMode,
        ],
      );
    }

    if (responsive.isDesktop) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: selectChild),
              rowGap,
              Expanded(child: dateTime),
              rowGap,
              Expanded(child: sessionMode),
            ],
          ),
          gap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: sessionType),
              rowGap,
              Expanded(child: duration),
            ],
          ),
        ],
      );
    }

    // Tablet: 2-column responsive grid — Duration is the odd fifth field
    // out, so it spans full width on its own trailing row rather than
    // leaving a half-empty row next to it.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: selectChild),
            rowGap,
            Expanded(child: dateTime),
          ],
        ),
        gap,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: sessionMode),
            rowGap,
            Expanded(child: sessionType),
          ],
        ),
        gap,
        duration,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(createSessionProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final responsive = Responsive(context);

        final horizontalPadding = responsive.horizontalPadding;

        Widget body = Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.all(horizontalPadding),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: responsive.sessionFormMaxWidth,
                    ),
                    child: Form(
                      key: _formKey,
                      child: _buildFormSections(responsive),
                    ),
                  ),
                ),
              ),
            ),

            if (state.error != null)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  0,
                  horizontalPadding,
                  responsive.h(10, tablet: 12, desktop: 14),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: responsive.sessionFormMaxWidth,
                    ),
                    child: Container(
                      width: double.infinity,
                      padding: responsive.allPadding(
                        12,
                        tablet: 14,
                        desktop: 16,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.softCoral.withValues(alpha: 0.1),
                        borderRadius: responsive.borderRadius(
                          10,
                          tablet: 12,
                          desktop: 12,
                        ),
                        border: Border.all(
                          color: AppColors.softCoral.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.error_outline,
                            color: AppColors.softCoral,
                            size: responsive.icon(18, tablet: 19, desktop: 20),
                          ),
                          responsive.gapW(8),
                          Expanded(
                            child: Text(
                              state.error!,
                              style: TextStyle(
                                color: AppColors.softCoral,
                                fontSize: responsive.sp(
                                  13,
                                  tablet: 14,
                                  desktop: 15,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            Container(
              color: AppColors.surface,
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                12,
                horizontalPadding,
                MediaQuery.of(context).padding.bottom + 16,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: responsive.sessionFormMaxWidth,
                  ),
                  child: AppButton(
                    label: 'Schedule Session',
                    loading: state.loading,
                    onPressed: _submit,
                    icon: Icons.event_available_outlined,
                  ),
                ),
              ),
            ),
          ],
        );

        // Center on tablet and desktop
        if (responsive.isTablet || responsive.isDesktop) {
          body = Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: responsive.sessionFormMaxWidth,
              ),
              child: body,
            ),
          );
        }

        return Scaffold(
          backgroundColor: AppColors.background,
          resizeToAvoidBottomInset: true,

          appBar: AppBar(
            title: Text(
              'Schedule Session',
              style: TextStyle(
                fontSize: responsive.sp(18, tablet: 20, desktop: 22),
              ),
            ),
            backgroundColor: AppColors.surface,
            elevation: 0,
            leading: IconButton(
              tooltip: 'Close',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context, true),
            ),
          ),

          body: SafeArea(child: body),
        );
      },
    );
  }
}
