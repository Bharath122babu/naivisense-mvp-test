import '../../../shared/widgets/confirm_appointment_save.dart';
import '../../../core/utils/appointment_time.dart';
import '../../auth/providers/auth_provider.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/error_handler_service.dart';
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
      if (_centre) {
        final staff = await ref
            .read(apiServiceProvider)
            .get('/users/therapists-overview');
        if (!mounted) return;
        _staff = (staff.data as List)
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
      }
      final now = appointmentWallTime(response.data['center_now'] as String);
      setState(() {
        _timezone = response.data['timezone'] as String;
        _centreToday = DateTime(now.year, now.month, now.day);
        if (!_contextReady) {
          final suggested = now.add(const Duration(hours: 1));
          _date = suggested;
          _time = TimeOfDay.fromDateTime(suggested);
        }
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

  List<Map<String, dynamic>> get _assignedStaff => _staff
      .where(
        (row) => (row['children'] as List? ?? []).whereType<Map>().any(
          (child) =>
              child['_id'] == _childId &&
              child['therapy_type'] == _selectedType,
        ),
      )
      .toList();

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
      if (_centre)
        DropdownButtonFormField<String>(
          key: ValueKey('$_childId/$_selectedType'),
          initialValue: _assignedStaff.any((row) => row['_id'] == _therapistId)
              ? _therapistId
              : null,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Assigned therapist'),
          items: _assignedStaff
              .map(
                (row) => DropdownMenuItem<String>(
                  value: row['_id'] as String,
                  child: Text(row['name'] as String),
                ),
              )
              .toList(),
          onChanged: (value) => setState(() => _therapistId = value),
          validator: (value) => value == null
              ? 'Select a therapist assigned to this child and therapy.'
              : null,
        ),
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
  String? _therapistId;
  List<Map<String, dynamic>> _staff = [];
  bool get _centre =>
      ref.read(authProvider).valueOrNull?.user?.role == 'center_head';
  String _type = '';
  List<Map<String, Object>> get _availableSessionTypes {
    final user = ref.read(authProvider).valueOrNull?.user;
    final children =
        ref.read(therapistChildrenProvider).valueOrNull ?? const <ChildModel>[];
    final child = children.where((child) => child.id == _childId).firstOrNull;
    if (user == null || child == null) return [];
    final assigned = child.therapists
        .where((assignment) => _centre || assignment.therapistId == user.id)
        .map((assignment) => assignment.therapyType)
        .toSet();
    return _sessionTypes
        .where((type) => assigned.contains(type['key']))
        .toList();
  }

  String get _selectedType {
    final types = _availableSessionTypes;
    if (types.any((type) => type['key'] == _type)) return _type;
    return types.firstOrNull?['key'] as String? ?? '';
  }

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
    Future.microtask(() {
      ref.read(createSessionProvider.notifier).clearError();
      _loadCalendarContext();
    });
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
      firstDate: _centreToday,
      lastDate: _centreToday.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null && mounted) setState(() => _time = picked);
  }

  Future<void> _submit() async {
    if (_confirming || ref.read(createSessionProvider).loading) return;
    if (!_contextReady) {
      AppToast.showError(context, 'Load the centre timezone before saving.');
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    if (_selectedType.isEmpty) {
      AppToast.showError(
        context,
        'No therapy assignment is available. Ask the centre head to check this child’s assignments.',
      );
      return;
    }
    final payload = {
      'child_id': _childId,
      if (_centre) 'therapist_id': _therapistId,
      'type': _selectedType,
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
        therapistId: _therapistId,
        location: _location.text.trim(),
        therapyType: payload['type'] as String,
        scheduledLocal: payload['scheduled_local'] as String,
        durationMin: _durationMin,
        changesMode: false,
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
        payload['type'] != _selectedType ||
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

    if (_centre && payload['therapist_id'] != _therapistId) {
      AppToast.showError(
        context,
        'The selected therapist changed. Review the booking and save again.',
      );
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
        onChanged: (value) => setState(() {
          _childId = value;
          _type = '';
          _therapistId = null;
          ref.read(createSessionProvider.notifier).clearError();
        }),
        onRetry: () => ref.invalidate(therapistChildrenProvider),
      ),
    );

    final sessionType = ProfileCard(
      title: 'Session Type',
      icon: Icons.category_outlined,
      child: _childId == null
          ? const Text('Select a child to see assigned therapies.')
          : children.isLoading
          ? const Text('Loading assigned therapies…')
          : _availableSessionTypes.isEmpty
          ? const Text(
              'No therapy assignment is available for this clinician and child. Ask the centre head to check the assignments.',
            )
          : SessionTypeSelector(
              sessionTypes: _availableSessionTypes,
              selectedType: _selectedType,
              onSelected: (value) => setState(() {
                _type = value;
                _therapistId = null;
                ref.read(createSessionProvider.notifier).clearError();
              }),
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
    ref.watch(authProvider);
    ref.watch(therapistChildrenProvider);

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
                      child: Column(
                        children: [
                          _appointmentContext(),
                          _buildFormSections(responsive),
                        ],
                      ),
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
                    onPressed: _selectedType.isEmpty ? null : _submit,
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
