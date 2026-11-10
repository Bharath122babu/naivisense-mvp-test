import '../../../shared/widgets/confirm_appointment_save.dart';
import '../../../core/utils/appointment_time.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/error_handler_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/features/reports/providers/therapist_provider.dart';
import 'package:naivisense/features/therapist/widgets/child_dropdown.dart';
import 'package:naivisense/features/therapist/widgets/date_time_selector.dart';
import 'package:naivisense/features/therapist/widgets/duration_selector.dart';
import 'package:naivisense/features/therapist/widgets/session_mode_selector.dart';
import 'package:naivisense/features/therapist/widgets/session_title.dart';
import 'package:naivisense/features/therapist/widgets/session_type_selector.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_toast.dart';
import '../providers/therapist_provider.dart';

class EditSessionScreen extends ConsumerStatefulWidget {
  final SessionModel session;
  const EditSessionScreen({super.key, required this.session});

  @override
  ConsumerState<EditSessionScreen> createState() => _EditSessionScreenState();
}

class _EditSessionScreenState extends ConsumerState<EditSessionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _location = TextEditingController();
  bool _contextReady = false;
  bool _confirming = false;
  String? _calendarError;
  String _timezone = '';
  DateTime _centreToday = DateTime.now();

  @override
  void dispose() {
    _location.dispose();
    super.dispose();
  }

  Future<void> _loadCalendarContext() async {
    try {
      final response = await ref
          .read(apiServiceProvider)
          .get('/sessions/calendar-context');
      if (!mounted) return;
      final now = appointmentWallTime(response.data['center_now'] as String);
      setState(() {
        _timezone = response.data['timezone'] as String;
        _centreToday = DateTime(now.year, now.month, now.day);
        _contextReady = true;
        _calendarError = null;
      });
    } catch (error) {
      if (mounted)
        setState(
          () => _calendarError = ErrorHandlerService.handle(error).message,
        );
    }
  }

  Widget _appointmentContext() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (!_contextReady) ...[
        Text(_calendarError ?? 'Loading centre timezone…'),
        TextButton(
          onPressed: _loadCalendarContext,
          child: const Text('Retry timezone'),
        ),
      ] else
        Text('Appointment time zone: $_timezone'),
      const SizedBox(height: 8),
      if (_mode == 'offline')
        TextFormField(
          controller: _location,
          maxLength: 2000,
          decoration: const InputDecoration(
            labelText: 'Centre / room / meeting location',
            helperText:
                'Offline appointments do not need Google Calendar or a Meet link.',
          ),
        )
      else
        const Text(
          'Online appointment. Meet setup runs after saving; your booking remains saved if Google needs attention.',
        ),
      const SizedBox(height: 12),
    ],
  );

  String? _childId;
  String _type = 'speech';
  String _mode = 'offline';
  int _durationMin = 45;

  late DateTime _date;
  late TimeOfDay _time;

  @override
  void initState() {
    super.initState();

    _childId = widget.session.childId;
    _type = widget.session.type;
    _mode = widget.session.mode;
    _durationMin = widget.session.durationMin;

    final localDateTime =
        widget.session.centerScheduledAt ??
        widget.session.scheduledAt.toLocal();
    _location.text = widget.session.offlineLocation ?? "";
    _timezone = widget.session.centerTimezone ?? "";
    Future.microtask(_loadCalendarContext);

    _date = localDateTime;
    _time = TimeOfDay.fromDateTime(localDateTime);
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
    final now = _centreToday;

    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(now) ? now : _date,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 90)),
    );

    if (picked == null) return;

    setState(() {
      _date = picked;

      final selected = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _time.hour,
        _time.minute,
      );

      if (selected.isBefore(now)) {
        _time = TimeOfDay.fromDateTime(now.add(const Duration(minutes: 1)));
      }
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);

    if (picked == null) return;

    final now = DateTime.now();

    final selectedDateTime = DateTime(
      _date.year,
      _date.month,
      _date.day,
      picked.hour,
      picked.minute,
    );

    if (selectedDateTime.isBefore(now)) {
      if (mounted) {
        AppToast.showError(context, 'Please select a future time.');
      }
      return;
    }

    setState(() => _time = picked);
  }

  bool get _dateTimeChanged {
    final original =
        widget.session.centerScheduledAt ??
        widget.session.scheduledAt.toLocal();

    return _date.year != original.year ||
        _date.month != original.month ||
        _date.day != original.day ||
        _time.hour != original.hour ||
        _time.minute != original.minute;
  }

  bool get _hasChanges {
    return _type != widget.session.type ||
        _mode != widget.session.mode ||
        _durationMin != widget.session.durationMin ||
        _dateTimeChanged ||
        _location.text.trim() != (widget.session.offlineLocation ?? "");
  }

  Future<void> _submit() async {
    if (_confirming || ref.read(editSessionProvider).loading) return;
    if (!_contextReady) {
      AppToast.showError(context, 'Load the centre timezone before saving.');
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    if (!_hasChanges) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No changes to update.')));
      return;
    }

    final payload = {
      if (widget.session.editVersion != null)
        'expected_edit_version': widget.session.editVersion,
      'child_id': _childId,
      'type': _type,
      'mode': _mode,
      'duration_min': _durationMin,
      'scheduled_local': appointmentWallPayload(
        _date,
        _time.hour,
        _time.minute,
      ),
      'offline_location': _mode == 'offline' ? _location.text.trim() : '',
    };

    setState(() => _confirming = true);
    try {
      if (!await confirmAppointmentSave(
        context,
        ref.read(apiServiceProvider),
        childId: _childId!,
        mode: _mode,
        therapistId: widget.session.therapistId,
        location: _location.text.trim(),
        therapyType: payload['type'] as String,
        scheduledLocal: payload['scheduled_local'] as String,
        durationMin: _durationMin,
        sessionId: widget.session.id,
        changesMode: _mode != widget.session.mode,
      ))
        return;
      if (!mounted) return;
    } catch (error) {
      if (mounted)
        AppToast.showError(context, ErrorHandlerService.handle(error).message);
      return;
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
    if (payload['mode'] != _mode ||
        payload['scheduled_local'] !=
            appointmentWallPayload(_date, _time.hour, _time.minute) ||
        payload['type'] != _type ||
        payload['duration_min'] != _durationMin ||
        payload['child_id'] != _childId ||
        payload['offline_location'] !=
            (_mode == 'offline' ? _location.text.trim() : '')) {
      if (mounted)
        AppToast.showError(
          context,
          'The form changed while preparing confirmation. Review it and save again.',
        );
      return;
    }

    final ok = await ref
        .read(editSessionProvider.notifier)
        .update(widget.session.id, payload);

    if (ok && mounted) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editSessionProvider);
    final children = ref.watch(therapistChildrenProvider);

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
                    constraints: BoxConstraints(maxWidth: responsive.formWidth),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _appointmentContext(),
                          SectionTitle(
                            title: 'Select Child',
                            icon: Icons.child_care_outlined,
                          ),

                          responsive.gapH(12, tablet: 14, desktop: 16),

                          ChildDropdown(
                            children: children,
                            selectedChildId: _childId,
                            onRetry: () =>
                                ref.invalidate(therapistChildrenProvider),
                            onChanged: (value) {
                              // Disabled while editing
                            },
                          ),

                          responsive.gapH(24, tablet: 28, desktop: 32),

                          SectionTitle(
                            title: 'Session Type',
                            icon: Icons.category_outlined,
                          ),

                          responsive.gapH(12, tablet: 14, desktop: 16),

                          SessionTypeSelector(
                            sessionTypes: _sessionTypes,
                            selectedType: _type,
                            onSelected: (value) {
                              setState(() => _type = value);
                            },
                          ),

                          responsive.gapH(24, tablet: 28, desktop: 32),

                          SectionTitle(
                            title: 'Date & Time',
                            icon: Icons.schedule_outlined,
                          ),

                          responsive.gapH(12, tablet: 14, desktop: 16),

                          DateTimeSelector(
                            date: _date,
                            time: _time,
                            onDateTap: _pickDate,
                            onTimeTap: _pickTime,
                          ),

                          responsive.gapH(24, tablet: 28, desktop: 32),

                          SectionTitle(
                            title: 'Duration',
                            icon: Icons.timelapse_outlined,
                          ),

                          responsive.gapH(12, tablet: 14, desktop: 16),

                          DurationSelector(
                            durations: _durations,
                            selectedDuration: _durationMin,
                            onSelected: (duration) {
                              setState(() => _durationMin = duration);
                            },
                          ),

                          responsive.gapH(24, tablet: 28, desktop: 32),

                          SectionTitle(
                            title: 'Session Mode',
                            icon: Icons.videocam_outlined,
                          ),

                          responsive.gapH(12, tablet: 14, desktop: 16),

                          SessionModeSelector(
                            selectedMode: _mode,
                            onSelected: (value) {
                              setState(() => _mode = value);
                            },
                          ),

                          responsive.gapH(16, tablet: 20, desktop: 24),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            if (state.error != null)
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                  vertical: 4,
                ),
                child: Text(
                  state.error!,
                  style: TextStyle(
                    color: AppColors.softCoral,
                    fontSize: responsive.sp(13, tablet: 14, desktop: 15),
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
                  constraints: BoxConstraints(maxWidth: responsive.formWidth),
                  child: AppButton(
                    label: "Update Session",
                    loading: state.loading,
                    onPressed: state.loading
                        ? null
                        : (_hasChanges ? _submit : null),
                    icon: Icons.edit_calendar_outlined,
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
              constraints: BoxConstraints(maxWidth: responsive.formWidth),
              child: body,
            ),
          );
        }

        return Scaffold(
          backgroundColor: AppColors.background,
          resizeToAvoidBottomInset: true,

          appBar: AppBar(
            title: Text(
              'Edit Session',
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
