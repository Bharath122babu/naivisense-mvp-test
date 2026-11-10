import '../../../shared/widgets/form_error_summary.dart';
import '../../../data/models/user.dart';
import 'package:naivisense/shared/widgets/form_draft_guard.dart';
import 'package:naivisense/core/utils/calendar_date.dart';
import 'package:naivisense/shared/widgets/date_form_field.dart';
import 'parent_enrollment_screen.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:flutter/material.dart';
import '../widgets/child_assignments_editor.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/schedule_entry.dart';
import 'package:naivisense/features/center_head/widgets/compact_enrollment_field_theme.dart';
import 'package:naivisense/features/center_head/widgets/enrollment_section_card.dart';
import 'package:naivisense/features/center_head/widgets/field_label.dart';
import 'package:naivisense/features/center_head/widgets/horizontal_options.dart';
import 'package:naivisense/features/center_head/widgets/schedule_picker.dart';
import 'package:naivisense/features/center_head/widgets/section_title.dart';
import 'package:naivisense/features/center_head/widgets/selectable_card_group.dart';
import 'package:naivisense/features/center_head/widgets/severity_card.dart';
import 'package:naivisense/features/center_head/widgets/step4_availability.dart'
    show kSlotDayNames;
import 'package:naivisense/features/center_head/widgets/step_indicator2.dart';
import 'package:naivisense/features/center_head/widgets/step_navigation_buttons2.dart';
import 'package:naivisense/features/center_head/widgets/therapist_dropdown.dart';
import 'package:naivisense/features/center_head/widgets/two_column_row.dart';
import 'package:naivisense/shared/widgets/app_toast.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/repositories/children_repository.dart';
import '../providers/enrollment_provider.dart';

class EnrollmentWizardScreen extends ConsumerStatefulWidget {
  // When present, the screen edits this existing child instead of
  // enrolling a new one — every step is prefilled from their real
  // record (see `_loadExisting`), and the final step calls
  // `PATCH /children/:id` instead of `POST /children`. Any field this
  // wizard doesn't itself manage (e.g. `nutrition_profile`, set
  // elsewhere) is untouched either way — the backend's update merges
  // only the keys sent, same as `POST` sets only the keys it always did.
  final String? existingChildId;

  const EnrollmentWizardScreen({super.key, this.existingChildId});

  bool get isEditing => existingChildId != null;

  @override
  ConsumerState<EnrollmentWizardScreen> createState() =>
      _EnrollmentWizardScreenState();
}

class _EnrollmentWizardScreenState
    extends ConsumerState<EnrollmentWizardScreen> {
  final _draft = FormDraftController();
  Map<String, dynamic> _captureDraft() => {
    '_step': _step,
    '_dob': _dob?.toIso8601String(),
    '_nameCtr': _nameCtr.text,
    '_nicknameCtr': _nicknameCtr.text,
    '_medCtr': _medCtr.text,
    '_progressCtr': _progressCtr.text,
    '_caregiverCtr': _caregiverCtr.text,
    '_consentByCtr': _consentByCtr.text,
    '_gender': _gender,
    '_parentId': _parentId,
    '_severity': _severity,
    '_birthHistory': _birthHistory,
    '_commLevel': _commLevel,
    '_socialLevel': _socialLevel,
    '_motorLevel': _motorLevel,
    '_behaviorPat': _behaviorPat,
    '_playType': _playType,
    '_parentInv': _parentInv,
    '_expectedEditVersion': _expectedEditVersion,
    '_prevMonths': _prevMonths,
    '_attentionMins': _attentionMins,
    '_screenTime': _screenTime,
    '_timeline': _timeline,
    '_milestonesDelay': _milestonesDelay,
    '_hearingIssues': _hearingIssues,
    '_visionIssues': _visionIssues,
    '_hadPrevTherapy': _hadPrevTherapy,
    '_consentGiven': _consentGiven,
    '_allowExternalAi': _allowExternalAi,
    '_diagnoses': _diagnoses.toList(),
    '_concerns': _concerns.toList(),
    '_prevTypes': _prevTypes.toList(),
    '_therapyTargets': _therapyTargets.toList(),
    '_goalPriorities': _goalPriorities.toList(),
    '_medications': _medications.toList(),
    '_originalAssignments': _originalAssignments,
    '_originalMedical': _originalMedical,
    '_safety': _safety,
    '_allergies': _allergies,
    '_allergyText': _allergyCtr.text,
    '_assignments': _therapistAssignments,
    '_schedules': {
      for (final e in _therapistSchedules.entries)
        e.key: e.value == null
            ? null
            : {
                'mode': e.value!.enrollmentMode,
                'days': e.value!.days,
                'from': e.value!.fromTime,
                'to': e.value!.toTime,
              },
    },
  };
  void _restoreDraft(Map<String, dynamic> data) {
    setState(() {
      _step = (data['_step'] as num? ?? 0).toInt();
      _dob = DateTime.tryParse(data['_dob']?.toString() ?? '');
      _nameCtr.text = data['_nameCtr']?.toString() ?? '';
      _nicknameCtr.text = data['_nicknameCtr']?.toString() ?? '';
      _medCtr.text = data['_medCtr']?.toString() ?? '';
      _progressCtr.text = data['_progressCtr']?.toString() ?? '';
      _caregiverCtr.text = data['_caregiverCtr']?.toString() ?? '';
      _consentByCtr.text = data['_consentByCtr']?.toString() ?? '';
      _gender = data['_gender'] as String? ?? _gender;
      _parentId = data['_parentId'] as String? ?? _parentId;
      _severity = data['_severity'] as String? ?? _severity;
      _birthHistory = data['_birthHistory'] as String? ?? _birthHistory;
      _commLevel = data['_commLevel'] as String? ?? _commLevel;
      _socialLevel = data['_socialLevel'] as String? ?? _socialLevel;
      _motorLevel = data['_motorLevel'] as String? ?? _motorLevel;
      _behaviorPat = data['_behaviorPat'] as String? ?? _behaviorPat;
      _playType = data['_playType'] as String? ?? _playType;
      _parentInv = data['_parentInv'] as String? ?? _parentInv;
      _expectedEditVersion =
          data['_expectedEditVersion'] as String? ?? _expectedEditVersion;
      _prevMonths = (data['_prevMonths'] as num? ?? _prevMonths).toInt();
      _attentionMins = (data['_attentionMins'] as num? ?? _attentionMins)
          .toDouble();
      _screenTime = (data['_screenTime'] as num? ?? _screenTime).toDouble();
      _timeline = (data['_timeline'] as num? ?? _timeline).toDouble();
      _milestonesDelay = data['_milestonesDelay'] as bool? ?? _milestonesDelay;
      _hearingIssues = data['_hearingIssues'] as bool? ?? _hearingIssues;
      _visionIssues = data['_visionIssues'] as bool? ?? _visionIssues;
      _hadPrevTherapy = data['_hadPrevTherapy'] as bool? ?? _hadPrevTherapy;
      _consentGiven = data['_consentGiven'] as bool? ?? _consentGiven;
      _allowExternalAi = data['_allowExternalAi'] as bool? ?? _allowExternalAi;
      _diagnoses
        ..clear()
        ..addAll(
          (data['_diagnoses'] as List? ?? []).map((value) => value.toString()),
        );
      _concerns
        ..clear()
        ..addAll(
          (data['_concerns'] as List? ?? []).map((value) => value.toString()),
        );
      _prevTypes
        ..clear()
        ..addAll(
          (data['_prevTypes'] as List? ?? []).map((value) => value.toString()),
        );
      _therapyTargets
        ..clear()
        ..addAll(
          (data['_therapyTargets'] as List? ?? []).map(
            (value) => value.toString(),
          ),
        );
      _goalPriorities
        ..clear()
        ..addAll(
          (data['_goalPriorities'] as List? ?? []).map(
            (value) => value.toString(),
          ),
        );
      _medications
        ..clear()
        ..addAll(
          (data['_medications'] as List? ?? []).map(
            (value) => value.toString(),
          ),
        );

      _originalAssignments = (data['_originalAssignments'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      _originalMedical = Map<String, dynamic>.from(
        data['_originalMedical'] as Map? ?? {},
      );
      _safety = Map<String, dynamic>.from(data['_safety'] as Map? ?? {});
      _allergies = (data['_allergies'] as List?)?.cast<String>();
      _allergyCtr.text = data['_allergyText'] as String? ?? '';
      _therapistAssignments
        ..clear()
        ..addAll(Map<String, String?>.from(data['_assignments'] as Map? ?? {}));
      _therapistSchedules.clear();
      for (final e in (data['_schedules'] as Map? ?? {}).entries) {
        final value = e.value;
        _therapistSchedules[e.key.toString()] = value is Map
            ? ScheduleEntry(
                enrollmentMode: value['mode'] as String,
                days: List<int>.from(value['days'] as List),
                fromTime: value['from'] as String,
                toTime: value['to'] as String,
              )
            : null;
      }
    });
  }

  int _step = 0;
  final _attemptedSteps = <int>{};
  final _formKeys = List.generate(6, (_) => GlobalKey<FormState>());

  final _nameCtr = TextEditingController();
  final _nicknameCtr = TextEditingController();
  DateTime? _dob;
  String _gender = '';
  String? _parentId;

  final _diagnoses = <String>{};
  String _severity = 'mild';
  final _concerns = <String>{};

  String _birthHistory = 'normal';
  bool _milestonesDelay = false;
  bool _hearingIssues = false;
  bool _visionIssues = false;
  final _medications = <String>[];
  final _medCtr = TextEditingController();
  bool _hadPrevTherapy = false;
  final _prevTypes = <String>{};
  int _prevMonths = 0;
  final _progressCtr = TextEditingController();

  String _commLevel = 'non_verbal';
  double _attentionMins = 5;
  String _socialLevel = 'avoids';
  String _motorLevel = 'low';
  String _behaviorPat = 'mixed';

  final _caregiverCtr = TextEditingController();
  double _screenTime = 2;
  String _playType = 'guided';
  String _parentInv = 'medium';

  final _therapyTargets = <String>{};
  List<Map<String, dynamic>> _originalAssignments = [];
  Map<String, dynamic> _originalMedical = {};
  Map<String, dynamic> _safety = {};
  List<String>? _allergies;
  final _allergyCtr = TextEditingController();
  final _therapistAssignments = <String, String?>{};
  final _therapistSchedules = <String, ScheduleEntry?>{};
  final _goalPriorities = <String>{};
  double _timeline = 6;
  final _consentByCtr = TextEditingController();
  bool _consentGiven = false;
  bool _allowExternalAi = false;
  String? _expectedEditVersion;

  static const _diagnosisOpts = [
    'ASD',
    'ADHD',
    'CP',
    'Speech Delay',
    'Dyslexia',
    'Down Syndrome',
    'Sensory Processing',
    'Global Delay',
    'Other',
  ];
  static const _concernOpts = [
    'Speech Delay',
    'Poor Attention',
    'Hyperactivity',
    'Social Issues',
    'Motor Difficulty',
    'Behavioral Challenges',
    'Feeding Issues',
    'Sleep Problems',
  ];
  static const _prevTherapyOpts = [
    'Speech Therapy',
    'Occupational Therapy',
    'Behavioral Therapy',
    'Physical Therapy',
    'Special Education',
    'ABA',
  ];
  static const _therapyTargetOpts = [
    'Speech & Language',
    'Occupational Therapy',
    'Behavioral Therapy',
    'Physical Therapy',
    'Special Education',
    'Social Skills',
    'Sensory Integration',
    'ABA',
  ];

  // Maps each Step 6 focus area to the backend's `therapy_type` enum
  // (children.schema.ts). Every _therapyTargetOpts value has an entry now
  // that the backend recognizes all 8 as therapist types.
  static const _therapyTypeMap = {
    'Speech & Language': 'speech',
    'Occupational Therapy': 'ot',
    'Behavioral Therapy': 'behavior',
    'Special Education': 'special_ed',
    'Physical Therapy': 'physical',
    'Social Skills': 'social_skills',
    'Sensory Integration': 'sensory_integration',
    'ABA': 'aba',
  };
  static const _goalOpts = [
    'Improve Speech',
    'Increase Attention',
    'Reduce Meltdowns',
    'Social Interaction',
    'Eye Contact',
    'Self-Care Skills',
    'Academic Readiness',
    'Motor Development',
    'Emotional Regulation',
  ];

  late double w;
  late double h;
  late bool isMobile;
  late bool isTablet;
  late bool isDesktop;

  bool _loadingExisting = false;
  String? _loadError;

  // Inverse of `_therapyTypeMap` — reverses a backend `therapy_type`
  // slug (e.g. "speech") back to the Step 6 label it came from (e.g.
  // "Speech & Language") so an existing child's `therapists[]` entries
  // can repopulate `_therapyTargets`/`_therapistAssignments`/
  // `_therapistSchedules`/`_sessionModes` the same way the UI itself
  // would have set them during original enrollment.
  static final _therapyTypeToLabel = {
    for (final e in _therapyTypeMap.entries) e.value: e.key,
  };

  @override
  void initState() {
    super.initState();
    if (widget.isEditing) _loadExisting();
  }

  Future<void> _loadExisting() async {
    setState(() => _loadingExisting = true);
    try {
      final raw = await ref
          .read(childrenRepositoryProvider)
          .getChildRaw(widget.existingChildId!);
      _expectedEditVersion = raw['updated_at'] as String?;

      _nameCtr.text = raw['name'] as String? ?? '';
      _nicknameCtr.text = raw['nickname'] as String? ?? '';
      final dobStr = raw['dob'] as String?;
      _dob = dobStr != null ? DateTime.tryParse(dobStr) : null;
      _gender = raw['gender'] as String? ?? '';
      _parentId = (raw['parent_id'] is Map)
          ? (raw['parent_id']['_id'] as String?)
          : raw['parent_id'] as String?;

      _diagnoses
        ..clear()
        ..addAll(
          (raw['diagnosis'] as List?)?.map((e) => e.toString()) ?? const [],
        );
      _severity = raw['severity'] as String? ?? 'mild';
      _concerns
        ..clear()
        ..addAll(
          (raw['primary_concerns'] as List?)?.map((e) => e.toString()) ??
              const [],
        );
      _therapyTargets
        ..clear()
        ..addAll(
          (raw['therapy_targets'] as List?)?.map((e) => e.toString()) ??
              const [],
        );

      final medical = (raw['medical'] as Map<String, dynamic>?) ?? const {};
      _birthHistory = medical['birth_history'] as String? ?? 'normal';
      _milestonesDelay = medical['milestones_delay'] as bool? ?? false;
      _originalMedical = Map<String, dynamic>.from(medical);
      _safety = {
        for (final key in ['seizures', 'choking_risk', 'behavioural_risk'])
          if (medical[key] is bool) key: medical[key],
      };
      _allergies = (medical['allergies'] as List?)?.cast<String>();
      _hearingIssues = medical['hearing_issues'] as bool? ?? false;
      _visionIssues = medical['vision_issues'] as bool? ?? false;
      _medications
        ..clear()
        ..addAll(
          (medical['current_medications'] as List?)?.map((e) => e.toString()) ??
              const [],
        );

      final prevTherapy =
          (raw['previous_therapy'] as Map<String, dynamic>?) ?? const {};
      _hadPrevTherapy = prevTherapy['had_therapy'] as bool? ?? false;
      _prevTypes
        ..clear()
        ..addAll(
          (prevTherapy['types'] as List?)?.map((e) => e.toString()) ?? const [],
        );
      _prevMonths = (prevTherapy['duration_months'] as num?)?.toInt() ?? 0;
      _progressCtr.text = prevTherapy['progress_noted'] as String? ?? '';

      final baseline =
          (raw['functional_baseline'] as Map<String, dynamic>?) ?? const {};
      _commLevel = baseline['communication_level'] as String? ?? 'non_verbal';
      _attentionMins =
          (baseline['attention_span_mins'] as num?)?.toDouble() ?? 5;
      _socialLevel = baseline['social_interaction'] as String? ?? 'avoids';
      _motorLevel = baseline['motor_skills'] as String? ?? 'low';
      _behaviorPat = baseline['behavior_pattern'] as String? ?? 'mixed';

      final homeContext =
          (raw['home_context'] as Map<String, dynamic>?) ?? const {};
      _caregiverCtr.text = homeContext['primary_caregiver'] as String? ?? '';
      _screenTime = (homeContext['screen_time_hours'] as num?)?.toDouble() ?? 2;
      _playType = homeContext['play_type'] as String? ?? 'guided';
      _parentInv = homeContext['parent_involvement'] as String? ?? 'medium';

      final goals = (raw['goals'] as Map<String, dynamic>?) ?? const {};
      _goalPriorities
        ..clear()
        ..addAll(
          (goals['priorities'] as List?)?.map((e) => e.toString()) ?? const [],
        );
      _timeline = (goals['timeline_months'] as num?)?.toDouble() ?? 6;

      final consent =
          (raw['consent_record'] as Map<String, dynamic>?) ?? const {};
      _consentByCtr.text = consent['given_by'] as String? ?? '';
      _consentGiven = consent['confirmed'] == true;
      _allowExternalAi = consent['allow_external_ai'] == true;

      _therapistAssignments.clear();
      _therapistSchedules.clear();
      _originalAssignments = (raw['therapists'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      for (final t in _originalAssignments) {
        final m = t;
        final slug = m['therapy_type'] as String? ?? '';
        final label = _therapyTypeToLabel[slug];
        if (label == null) continue;
        final therapistIdRaw = m['therapist_id'];
        final therapistId = therapistIdRaw is Map
            ? therapistIdRaw['_id'] as String?
            : therapistIdRaw as String?;
        m['therapist_id'] = therapistId;
        if (_therapistAssignments.containsKey(label)) continue;
        _therapistAssignments[label] = therapistId;
        _therapyTargets.add(label);

        final scheduleList = m['schedule'] as List?;
        if (scheduleList != null && scheduleList.isNotEmpty) {
          final s = scheduleList.first as Map<String, dynamic>;
          _therapistSchedules[label] = ScheduleEntry(
            enrollmentMode: s['enrollment_mode'] as String? ?? 'offline',
            days:
                (s['days'] as List?)?.map((e) => (e as num).toInt()).toList() ??
                [],
            fromTime: s['from_time'] as String? ?? '',
            toTime: s['to_time'] as String? ?? '',
          );
        }
      }
    } catch (e) {
      _loadError = ErrorHandlerService.handle(e).message;
    } finally {
      if (mounted) setState(() => _loadingExisting = false);
    }
  }

  void _initResponsive(BoxConstraints constraints, BuildContext context) {
    w = constraints.maxWidth;
    h = constraints.maxHeight;

    isMobile = w < 600;
    isTablet = w >= 600 && w < 1024;
    isDesktop = w >= 1024;
  }

  @override
  void dispose() {
    _nameCtr.dispose();
    _nicknameCtr.dispose();
    _medCtr.dispose();
    _allergyCtr.dispose();
    _progressCtr.dispose();
    _caregiverCtr.dispose();
    _consentByCtr.dispose();
    super.dispose();
  }

  void _next() {
    if (ref.read(enrollmentProvider).loading) return;
    setState(() => _attemptedSteps.add(_step));
    final invalid = _formKeys[_step].currentState?.validateGranularly();
    if (invalid != null && invalid.isNotEmpty) {
      Scrollable.ensureVisible(invalid.first.context, alignment: .1);
      return;
    }
    FocusScope.of(context).unfocus();
    if (_step == 5) {
      _submit();
      return;
    }
    setState(() => _step++);
    _scrollToStep();
  }

  void _back() {
    FocusScope.of(context).unfocus();
    if (_step > 0) setState(() => _step--);
    _scrollToStep();
  }

  void _scrollToStep() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    final target = _formKeys[_step].currentContext;
    if (target != null) Scrollable.ensureVisible(target, alignment: 0);
  });

  List<Map<String, dynamic>> _assignmentPayload() {
    final result = <Map<String, dynamic>>[];
    for (final entry in _therapistAssignments.entries) {
      if (!_therapyTypeMap.containsKey(entry.key)) continue;
      final type = _therapyTypeMap[entry.key]!;
      final originals = _originalAssignments
          .where((row) => row['therapy_type'] == type)
          .toList();
      if (entry.value == null) {
        for (final extra in originals.skip(1)) {
          result.add({
            'therapist_id': extra['therapist_id'],
            'therapy_type': type,
            'schedule': extra['schedule'],
          });
        }
        continue;
      }
      final schedule = _therapistSchedules[entry.key];
      if (schedule == null) continue;
      result.add({
        'therapist_id': entry.value,
        'therapy_type': type,
        'schedule': [
          {
            'enrollment_mode': schedule.enrollmentMode,
            'days': schedule.days,
            'from_time': schedule.fromTime,
            'to_time': schedule.toTime,
          },
          ...originals.isEmpty
              ? <dynamic>[]
              : (originals.first['schedule'] as List? ?? []).skip(1),
        ],
      });
      for (final extra in originals.skip(1)) {
        if (extra['therapist_id'] == entry.value) {
          final primary = result.firstWhere(
            (row) =>
                row['therapy_type'] == type &&
                row['therapist_id'] == entry.value,
          );
          (primary['schedule'] as List).addAll(
            extra['schedule'] as List? ?? [],
          );
          continue;
        }
        result.add({
          'therapist_id': extra['therapist_id'],
          'therapy_type': type,
          'schedule': extra['schedule'],
        });
      }
    }
    result.addAll(
      _originalAssignments.where(
        (row) => !_therapyTypeToLabel.containsKey(row['therapy_type']),
      ),
    );
    return result;
  }

  Future<void> _manageAssignments(List<UserModel> clinicians) async {
    final edited = await editChildAssignments(
      context,
      _assignmentPayload(),
      clinicians,
      _therapyTypeToLabel,
    );
    if (edited == null || !mounted) return;
    setState(() {
      _originalAssignments = edited;
      _therapistAssignments.clear();
      _therapistSchedules.clear();
      for (final row in edited) {
        final label = _therapyTypeToLabel[row['therapy_type']];
        if (label == null || _therapistAssignments.containsKey(label)) continue;
        _therapyTargets.add(label);
        _therapistAssignments[label] = row['therapist_id'] as String;
        final slot = (row['schedule'] as List).first as Map;
        _therapistSchedules[label] = ScheduleEntry(
          enrollmentMode: slot['enrollment_mode'] as String,
          days: (slot['days'] as List).cast<int>(),
          fromTime: slot['from_time'] as String,
          toTime: slot['to_time'] as String,
        );
      }
    });
  }

  void _reviewServerFields() {
    final fields =
        (ref.read(enrollmentProvider).errorDetails?['validation_fields']
                    as List? ??
                [])
            .cast<String>();
    final steps = {
      'name': 0,
      'dob': 0,
      'gender': 0,
      'parent_id': 0,
      'diagnosis': 1,
      'medical': 2,
      'previous_therapy': 2,
      'functional_baseline': 3,
      'home_context': 3,
      'therapists': 4,
      'therapy_targets': 4,
      'consent_record': 5,
      'goals': 5,
    };
    final step = fields
        .map((field) => steps[field])
        .whereType<int>()
        .firstOrNull;
    if (step != null) setState(() => _step = step);
    _scrollToStep();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _formKeys[_step].currentState?.validate();
    });
  }

  Future<void> _submit() async {
    if (!_consentGiven || _consentByCtr.text.trim().isEmpty) {
      AppToast.showError(
        context,
        'Confirm guardian consent before enrolling the child.',
      );
      return;
    }
    // Validate therapist schedules
    for (final entry in _therapistAssignments.entries) {
      if (entry.value == null) continue;

      final sched = _therapistSchedules[entry.key];

      if (sched == null ||
          sched.days.isEmpty ||
          sched.fromTime.isEmpty ||
          sched.toTime.isEmpty) {
        AppToast.showError(
          context,
          'Please complete the schedule for "${entry.key}".',
        );
        return;
      }
      if (sched.fromTime.compareTo(sched.toTime) >= 0) {
        AppToast.showError(
          context,
          'Schedule start must be before end for "${entry.key}".',
        );
        return;
      }
    }

    final now = DateTime.now().toUtc().toIso8601String();

    final payload = {
      'name': _nameCtr.text.trim(),

      if (_nicknameCtr.text.isNotEmpty) 'nickname': _nicknameCtr.text.trim(),

      'dob': calendarDate(_dob!),
      'gender': _gender,
      'parent_id': _parentId,

      'therapists': _assignmentPayload(),

      'diagnosis': _diagnoses.toList(),

      'severity': _severity,

      'primary_concerns': _concerns.toList(),

      'therapy_targets': _therapyTargets.toList(),

      'medical': {
        ..._originalMedical,
        ..._safety,
        if (_allergies != null) 'allergies': _allergies,
        'birth_history': _birthHistory,
        'milestones_delay': _milestonesDelay,
        'hearing_issues': _hearingIssues,
        'vision_issues': _visionIssues,
        'current_medications': _medications,
      },

      'previous_therapy': {
        'had_therapy': _hadPrevTherapy,
        'types': _prevTypes.toList(),
        'duration_months': _prevMonths,
        'progress_noted': _progressCtr.text.trim(),
      },

      'functional_baseline': {
        'communication_level': _commLevel,
        'attention_span_mins': _attentionMins.round(),
        'social_interaction': _socialLevel,
        'motor_skills': _motorLevel,
        'behavior_pattern': _behaviorPat,
      },

      'home_context': {
        'primary_caregiver': _caregiverCtr.text.trim(),
        'screen_time_hours': _screenTime,
        'play_type': _playType,
        'parent_involvement': _parentInv,
      },

      'goals': {
        'priorities': _goalPriorities.toList(),
        'timeline_months': _timeline.round(),
      },

      'consent_record': {
        'confirmed': _consentGiven,
        'allow_external_ai': _allowExternalAi,
        'given_at': now,
        'given_by': _consentByCtr.text.trim(),
      },
    };

    if (widget.isEditing && _expectedEditVersion != null) {
      payload['expected_edit_version'] = _expectedEditVersion;
    }
    final notifier = ref.read(enrollmentProvider.notifier);
    final ok = widget.isEditing
        ? await notifier.update(widget.existingChildId!, payload)
        : await notifier.submit(payload);

    if (!ok && mounted) _reviewServerFields();
    if (ok && mounted) {
      final warning = ref.read(enrollmentProvider).recurrenceWarning;
      if (warning != null) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: const Text('Child saved — booking needs attention'),
            scrollable: true,
            content: Text(warning),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Understood'),
              ),
            ],
          ),
        );
        if (!mounted) return;
      }
      if (widget.isEditing) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Child updated'),
            backgroundColor: AppColors.mintGreen,
          ),
        );
      }
      _draft.completed = true;
      Navigator.pop(context);
    }
  }

  // Turns a slot-conflict's structured error details (therapist name,
  // available_slots, session_modes — see slot.helper.ts's AppError) into
  // a readable multi-line message. Falls back to the plain message for
  // any other kind of error (network errors, other validation failures).
  String _formatEnrollmentError(
    String fallback,
    Map<String, dynamic>? details,
  ) {
    if (details == null || details['available_slots'] is! List) {
      return fallback;
    }

    final name = details['therapist_name'] as String? ?? 'This therapist';
    final slots = (details['available_slots'] as List)
        .cast<Map<String, dynamic>>();
    final modes = (details['session_modes'] as List?)?.cast<String>() ?? [];

    final slotText = slots.isEmpty
        ? 'no availability on record'
        : slots
              .map((s) {
                final day = (s['day'] as num?)?.toInt();
                final dayName =
                    (day != null && day >= 0 && day < kSlotDayNames.length)
                    ? kSlotDayNames[day].substring(0, 3)
                    : '?';
                return '$dayName ${s['from_time']}–${s['to_time']}';
              })
              .join(', ');

    final modeText = modes.isEmpty ? '' : ' (${modes.join(', ')})';

    return '$name is not available for the requested slot.\n'
        'Available: $slotText$modeText';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(enrollmentProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        _initResponsive(constraints, context);

        final scale = isMobile
            ? 1.0
            : isTablet
            ? 1.1
            : 1.25;

        return FormDraftGuard(
          draftKey: 'child-enrollment:${widget.existingChildId ?? 'new'}',
          controller: _draft,
          capture: _captureDraft,
          restore: _restoreDraft,
          ready: !_loadingExisting && _loadError == null,
          child: Scaffold(
            backgroundColor: AppColors.background,
            appBar: AppBar(
              title: Text(
                widget.isEditing ? 'Edit Child' : 'New Child Enrollment',
              ),
              backgroundColor: AppColors.surface,
              elevation: 0,
              leading: IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            body: _loadingExisting
                ? const Center(child: CircularProgressIndicator())
                : _loadError != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Failed to load child: $_loadError',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 820),
                      child: Column(
                        children: [
                          StepIndicator(
                            currentStep: _step,
                            stepTitles: const [
                              'Child Information',
                              'Family Background',
                              'Medical History',
                              'Functional Assessment',
                              'Therapy & Schedule',
                              'Goals & Consent',
                            ],
                          ),
                          Expanded(
                            child: SingleChildScrollView(
                              padding: EdgeInsets.all(14 * scale),
                              child: CompactEnrollmentFieldTheme(
                                child: Form(
                                  key: _formKeys[_step],
                                  autovalidateMode:
                                      _attemptedSteps.contains(_step)
                                      ? AutovalidateMode.onUserInteraction
                                      : AutovalidateMode.disabled,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (state.error != null)
                                        FormErrorSummary(
                                          message: _formatEnrollmentError(
                                            state.error!,
                                            state.errorDetails,
                                          ),
                                          onReview: _reviewServerFields,
                                        ),
                                      _buildCurrentStep(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          StepNavigationButtons(
                            currentStep: _step,
                            loading: state.loading,
                            onBack: _back,
                            onNext: _next,
                            finalLabel: widget.isEditing
                                ? 'Save Changes'
                                : 'Submit Enrollment',
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        );
      },
    );
  }

  Widget _buildCurrentStep() {
    return switch (_step) {
      0 => _buildStep1(),
      1 => _buildStep2(),
      2 => _buildStep3(),
      3 => _buildStep4(),
      4 => _buildStep5(),
      _ => _buildStep6(),
    };
  }

  Widget _buildStep1() {
    final ui = Responsive(context);
    final parents = ref.watch(parentsProvider);

    final fieldSpacing = ui.sh(ui.isMobile ? 14 : 18);

    final identityFields = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TwoColumnRow(
          left: TextFormField(
            autovalidateMode: AutovalidateMode.onUserInteraction,
            controller: _nameCtr,
            textCapitalization: TextCapitalization.words,
            style: TextStyle(
              fontSize: ui.ssp(14),
              color: AppColors.textPrimary,
            ),
            decoration: InputDecoration(
              labelText: 'Full Name *',
              prefixIcon: const Icon(Icons.person_outline),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(ui.sRadius(12)),
              ),
            ),
            validator: (v) =>
                v == null || v.trim().isEmpty ? 'Enter child name' : null,
          ),

          right: TextFormField(
            controller: _nicknameCtr,
            textCapitalization: TextCapitalization.words,
            style: TextStyle(
              fontSize: ui.ssp(14),
              color: AppColors.textPrimary,
            ),
            decoration: InputDecoration(
              labelText: 'Nickname (Optional)',
              prefixIcon: const Icon(Icons.face_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(ui.sRadius(12)),
              ),
            ),
          ),
        ),

        SizedBox(height: fieldSpacing),

        ui.isMobile
            ? Column(
                children: [
                  // DOB
                  DateFormField(
                    value: _dob,
                    onChanged: (date) => setState(() => _dob = date),
                    firstDate: DateTime(1900),
                    lastDate: DateTime.now(),
                    initialDate: DateTime(2018),
                    style: TextStyle(
                      fontSize: ui.ssp(14),
                      color: AppColors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Date of Birth *',
                      hintText: 'Select Date of Birth',
                      prefixIcon: const Icon(Icons.calendar_today_outlined),
                      suffixIcon: const Icon(Icons.keyboard_arrow_down_rounded),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(ui.sRadius(12)),
                      ),
                    ),
                    validator: (_) =>
                        _dob == null ? 'Select date of birth' : null,
                  ),

                  SizedBox(height: fieldSpacing),

                  // Gender
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      itemHeight: null,
                      initialValue: _gender.isEmpty ? null : _gender,
                      style: TextStyle(
                        fontSize: ui.ssp(14),
                        color: AppColors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Gender *',
                        prefixIcon: const Icon(Icons.wc_outlined),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(ui.sRadius(12)),
                        ),
                      ),
                      hint: const Text('Select Gender'),
                      items: const [
                        DropdownMenuItem(value: 'boy', child: Text('Boy')),
                        DropdownMenuItem(value: 'girl', child: Text('Girl')),
                        DropdownMenuItem(value: 'other', child: Text('Other')),
                      ],
                      onChanged: (v) => setState(() => _gender = v ?? ''),
                      validator: (v) =>
                          v == null || v.isEmpty ? 'Select gender' : null,
                    ),
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: DateFormField(
                      value: _dob,
                      onChanged: (date) => setState(() => _dob = date),
                      firstDate: DateTime(1900),
                      lastDate: DateTime.now(),
                      initialDate: DateTime(2018),
                      style: TextStyle(
                        fontSize: ui.ssp(14),
                        color: AppColors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Date of Birth *',
                        hintText: 'Select Date of Birth',
                        prefixIcon: const Icon(Icons.calendar_today_outlined),
                        suffixIcon: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(ui.sRadius(12)),
                        ),
                      ),
                      validator: (_) =>
                          _dob == null ? 'Select date of birth' : null,
                    ),
                  ),

                  SizedBox(width: fieldSpacing),

                  Expanded(
                    flex: 2,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        itemHeight: null,
                        initialValue: _gender.isEmpty ? null : _gender,
                        style: TextStyle(
                          fontSize: ui.ssp(14),
                          color: AppColors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Gender *',
                          prefixIcon: const Icon(Icons.wc_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(ui.sRadius(12)),
                          ),
                        ),
                        hint: const Text("Select Gender"),
                        items: const [
                          DropdownMenuItem(value: 'boy', child: Text('Boy')),
                          DropdownMenuItem(value: 'girl', child: Text('Girl')),
                          DropdownMenuItem(
                            value: 'other',
                            child: Text('Other'),
                          ),
                        ],
                        onChanged: (v) => setState(() => _gender = v ?? ''),
                        validator: (v) =>
                            v == null || v.isEmpty ? 'Select gender' : null,
                      ),
                    ),
                  ),
                ],
              ),
      ],
    );

    final list = parents.asData?.value ?? [];
    final available = list.any((u) => u.id == _parentId);
    final parentField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          isExpanded: true,
          itemHeight: null,
          key: ValueKey(
            'parent-${parents.isLoading}-${parents.hasError}-${list.map((u) => u.id).join(',')}',
          ),
          initialValue: available ? _parentId : null,
          style: TextStyle(fontSize: ui.ssp(14), color: AppColors.textPrimary),
          decoration: InputDecoration(
            labelText: 'Parent *',
            prefixIcon: const Icon(Icons.family_restroom_outlined),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(ui.sRadius(12)),
            ),
          ),
          hint: Text(parents.isLoading ? 'Loading parents…' : 'Select Parent'),
          items: list
              .map(
                (u) => DropdownMenuItem(
                  value: u.id,
                  child: Text(
                    '${u.name} (${u.phone})',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: list.isEmpty ? null : (v) => setState(() => _parentId = v),
          validator: (v) => v == null || !list.any((u) => u.id == v)
              ? 'Select a parent'
              : null,
        ),
        if (parents.isLoading) const LinearProgressIndicator(),
        if (parents.hasError) ...[
          const Text('Could not load parents. Please retry.'),
          TextButton(
            onPressed: () => ref.invalidate(parentsProvider),
            child: const Text('Retry'),
          ),
        ] else if (!parents.isLoading && list.isEmpty) ...[
          const Text('Invite a parent before enrolling a child.'),
          TextButton(
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ParentEnrollmentScreen(),
                ),
              );
              if (mounted) ref.invalidate(parentsProvider);
            },
            child: const Text('Invite Parent'),
          ),
        ],
      ],
    );

    // Always one card, identity fields then parent selection — desktop
    // used to split this into two side-by-side cards ("Child Information"
    // / "Parent"), each squeezed to roughly half the wizard's own
    // (already width-capped) content column, with the "Parent" card left
    // mostly empty next to a much taller "Child Information" card (which
    // itself splits Name|Nickname and DOB|Gender into even narrower
    // columns inside that half-width card). One full-width card gives
    // every field real room and matches how every other step in this
    // wizard already renders.
    return EnrollmentSectionCard(
      title: 'Child Information',
      icon: Icons.child_care,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          identityFields,
          SizedBox(height: fieldSpacing),
          parentField,
        ],
      ),
    );
  }

  Widget _buildStep2() {
    final ui = Responsive(context);

    final gap = ui.sh(ui.isMobile ? 14 : 18);

    return EnrollmentSectionCard(
      title: 'Diagnosis & Severity',
      icon: Icons.medical_information_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const FieldLabel(text: 'Diagnosis * (select all that apply)'),

          SizedBox(height: ui.sh(8)),

          SelectableCardGroup(
            options: _diagnosisOpts,
            selected: _diagnoses,
            onTap: (v) {
              setState(() {
                _diagnoses.contains(v)
                    ? _diagnoses.remove(v)
                    : _diagnoses.add(v);
              });
            },
            validator: _diagnoses.isEmpty
                ? 'Please select at least one diagnosis'
                : null,
          ),

          SizedBox(height: gap),

          const FieldLabel(text: 'Severity Level *'),

          SizedBox(height: ui.sh(8)),

          Wrap(
            spacing: ui.sw(4),
            runSpacing: ui.sh(4),
            children: [
              SeverityCard(
                ui: ui,
                value: 'mild',
                title: 'Mild',
                color: AppColors.mintGreen,
                selectedValue: _severity,
                onChanged: (v) => setState(() => _severity = v),
              ),

              SeverityCard(
                ui: ui,
                value: 'moderate',
                title: 'Moderate',
                color: AppColors.warmYellow,
                selectedValue: _severity,
                onChanged: (v) => setState(() => _severity = v),
              ),

              SeverityCard(
                ui: ui,
                value: 'severe',
                title: 'Severe',
                color: AppColors.softCoral,
                selectedValue: _severity,
                onChanged: (v) => setState(() => _severity = v),
              ),
            ],
          ),

          SizedBox(height: gap),

          FieldLabel(text: 'Primary Concerns (select all that apply)'),

          SizedBox(height: ui.sh(8)),

          SelectableCardGroup(
            options: _concernOpts,
            selected: _concerns,
            onTap: (v) {
              setState(() {
                _concerns.contains(v) ? _concerns.remove(v) : _concerns.add(v);
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStep3() {
    final ui = Responsive(context);

    final gap = ui.sh(ui.isMobile ? 14 : 18);

    return EnrollmentSectionCard(
      title: 'Medical Information',
      icon: Icons.history_edu_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Optional safety information. Not recorded is different from No.',
          ),
          for (final entry in const {
            'seizures': 'Seizures',
            'choking_risk': 'Choking / swallowing difficulty',
            'behavioural_risk': 'Runs away, self-injury or aggression',
          }.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DropdownButtonFormField<String>(
                key: ValueKey('${entry.key}/${_safety[entry.key]}'),
                initialValue: !_safety.containsKey(entry.key)
                    ? 'unknown'
                    : _safety[entry.key] == true
                    ? 'yes'
                    : 'no',
                decoration: InputDecoration(labelText: entry.value),
                items: const [
                  DropdownMenuItem(
                    value: 'unknown',
                    child: Text('Not recorded'),
                  ),
                  DropdownMenuItem(value: 'yes', child: Text('Yes')),
                  DropdownMenuItem(value: 'no', child: Text('No')),
                ],
                onChanged: (value) => setState(() {
                  if (value == 'unknown') {
                    _safety.remove(entry.key);
                    _originalMedical.remove(entry.key);
                  } else {
                    _safety[entry.key] = value == 'yes';
                  }
                }),
              ),
            ),
          Material(
            color: Colors.transparent,
            child: CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Allergy information recorded'),
              subtitle: const Text(
                'Leave unchecked if unknown. A recorded empty list means no known allergies were reported.',
              ),
              value: _allergies != null,
              onChanged: (value) => setState(() {
                _allergies = value == true ? <String>[] : null;
                if (value != true) _originalMedical.remove('allergies');
              }),
            ),
          ),
          if (_allergies != null) ...[
            TextFormField(
              controller: _allergyCtr,
              maxLength: 1000,
              decoration: InputDecoration(
                labelText: 'Allergy (food, latex, play materials)',
                suffixIcon: IconButton(
                  tooltip: 'Add allergy',
                  icon: const Icon(Icons.add),
                  onPressed: () => setState(() {
                    final value = _allergyCtr.text.trim();
                    if (value.isNotEmpty &&
                        _allergies!.length < 100 &&
                        !_allergies!.contains(value))
                      _allergies!.add(value);
                    _allergyCtr.clear();
                  }),
                ),
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final allergy in _allergies!)
                  InputChip(
                    label: Text(allergy),
                    onDeleted: () =>
                        setState(() => _allergies!.remove(allergy)),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),

          TwoColumnRow(
            left: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FieldLabel(text: 'Birth History *'),

                SizedBox(height: ui.sh(10)),

                Wrap(
                  spacing: ui.sw(8),
                  runSpacing: ui.sh(8),
                  children: [
                    SeverityCard(
                      ui: ui,
                      value: 'normal',
                      title: 'Normal',
                      color: AppColors.mintGreen,
                      selectedValue: _birthHistory,
                      onChanged: (v) {
                        setState(() {
                          _birthHistory = v;
                        });
                      },
                    ),

                    SeverityCard(
                      ui: ui,
                      value: 'premature',
                      title: 'Premature',
                      color: AppColors.warmYellow,
                      selectedValue: _birthHistory,
                      onChanged: (v) {
                        setState(() {
                          _birthHistory = v;
                        });
                      },
                    ),

                    SeverityCard(
                      ui: ui,
                      value: 'complications',
                      title: 'Complications',
                      color: AppColors.softCoral,
                      selectedValue: _birthHistory,
                      onChanged: (v) {
                        setState(() {
                          _birthHistory = v;
                        });
                      },
                    ),
                  ],
                ),
              ],
            ),

            right: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FieldLabel(text: 'Development Flags'),

                SizedBox(height: ui.sh(10)),

                SelectableCardGroup(
                  options: const [
                    'Milestones Delayed',
                    'Hearing Issues',
                    'Vision Issues',
                  ],
                  selected: {
                    if (_milestonesDelay) 'Milestones Delayed',
                    if (_hearingIssues) 'Hearing Issues',
                    if (_visionIssues) 'Vision Issues',
                  },
                  onTap: (value) {
                    setState(() {
                      switch (value) {
                        case 'Milestones Delayed':
                          _milestonesDelay = !_milestonesDelay;
                          break;

                        case 'Hearing Issues':
                          _hearingIssues = !_hearingIssues;
                          break;

                        case 'Vision Issues':
                          _visionIssues = !_visionIssues;
                          break;
                      }
                    });
                  },
                ),
              ],
            ),
          ),

          SizedBox(height: gap),

          const FieldLabel(text: 'Current Medications'),

          SizedBox(height: ui.sh(10)),

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: _medCtr,
                  style: TextStyle(
                    fontSize: ui.ssp(14),
                    color: AppColors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Enter medication name',
                    prefixIcon: const Icon(Icons.medication_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(ui.sRadius(12)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(ui.sRadius(12)),
                      borderSide: const BorderSide(color: AppColors.divider),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(ui.sRadius(12)),
                      borderSide: const BorderSide(
                        color: AppColors.primaryBlue,
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ),

              SizedBox(width: ui.sw(8)),

              FilledButton.icon(
                onPressed: () {
                  final medicine = _medCtr.text.trim();

                  if (medicine.isEmpty) return;

                  setState(() {
                    if (!_medications.contains(medicine)) {
                      _medications.add(medicine);
                    }
                    _medCtr.clear();
                  });
                },
                icon: const Icon(Icons.add),
                label: const Text("Add"),
              ),
            ],
          ),

          if (_medications.isNotEmpty) ...[
            SizedBox(height: ui.sh(12)),

            Wrap(
              spacing: ui.sw(8),
              runSpacing: ui.sh(8),
              children: _medications.map((medicine) {
                return Chip(
                  avatar: const Icon(
                    Icons.medication,
                    size: 16,
                    color: AppColors.primaryBlue,
                  ),
                  label: Text(medicine, style: TextStyle(fontSize: ui.ssp(13))),
                  deleteIcon: const Icon(Icons.close, size: 16),
                  onDeleted: () {
                    setState(() {
                      _medications.remove(medicine);
                    });
                  },
                );
              }).toList(),
            ),
          ],

          SizedBox(height: gap),

          const FieldLabel(text: 'Previous Therapy History *'),

          SizedBox(height: ui.sh(10)),

          SelectableCardGroup(
            options: const ['Yes', 'No'],
            selected: {_hadPrevTherapy ? 'Yes' : 'No'},
            onTap: (value) {
              setState(() {
                _hadPrevTherapy = value == 'Yes';
              });
            },
          ),

          if (_hadPrevTherapy) ...[
            SizedBox(height: gap),

            const FieldLabel(text: 'Previous Therapy Types'),

            SizedBox(height: ui.sh(10)),

            SelectableCardGroup(
              options: _prevTherapyOpts,
              selected: _prevTypes,
              onTap: (v) {
                setState(() {
                  _prevTypes.contains(v)
                      ? _prevTypes.remove(v)
                      : _prevTypes.add(v);
                });
              },
            ),

            SizedBox(height: gap),

            ui.isMobile
                ? Column(
                    children: [
                      TextFormField(
                        keyboardType: TextInputType.number,
                        style: TextStyle(
                          fontSize: ui.ssp(14),
                          color: AppColors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Duration (Months)',
                          prefixIcon: const Icon(Icons.schedule_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(ui.sRadius(12)),
                          ),
                        ),
                        onChanged: (v) => _prevMonths = int.tryParse(v) ?? 0,
                      ),

                      SizedBox(height: gap),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          keyboardType: TextInputType.number,
                          style: TextStyle(
                            fontSize: ui.ssp(14),
                            color: AppColors.textPrimary,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Duration (Months)',
                            prefixIcon: const Icon(Icons.schedule_outlined),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                ui.sRadius(12),
                              ),
                            ),
                          ),
                          onChanged: (v) => _prevMonths = int.tryParse(v) ?? 0,
                        ),
                      ),

                      const Spacer(),
                    ],
                  ),

            SizedBox(height: gap),
            TextFormField(
              controller: _progressCtr,
              style: TextStyle(
                fontSize: ui.ssp(14),
                color: AppColors.textPrimary,
              ),
              minLines: 3,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Progress Observed',
                hintText: 'Describe improvements from previous therapy',
                alignLabelWithHint: true,
                prefixIcon: const Icon(Icons.trending_up_outlined),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(ui.sRadius(12)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(ui.sRadius(12)),
                  borderSide: const BorderSide(color: AppColors.divider),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(ui.sRadius(12)),
                  borderSide: const BorderSide(
                    color: AppColors.primaryBlue,
                    width: 2,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStep4() {
    final ui = Responsive(context);

    return EnrollmentSectionCard(
      title: 'Functional Baseline',
      icon: Icons.insights_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          HorizontalOptions(
            title: 'Communication',
            icon: Icons.record_voice_over_outlined,
            children: [
              SeverityCard(
                ui: ui,
                value: 'non_verbal',
                title: 'Non-Verbal',
                color: AppColors.softCoral,
                selectedValue: _commLevel,
                onChanged: (v) => setState(() => _commLevel = v),
              ),

              SeverityCard(
                ui: ui,
                value: 'single_words',
                title: 'Single Words',
                color: AppColors.warmYellow,
                selectedValue: _commLevel,
                onChanged: (v) => setState(() => _commLevel = v),
              ),

              SeverityCard(
                ui: ui,
                value: 'phrases',
                title: 'Phrases',
                color: AppColors.primaryBlue,
                selectedValue: _commLevel,
                onChanged: (v) => setState(() => _commLevel = v),
              ),

              SeverityCard(
                ui: ui,
                value: 'sentences',
                title: 'Sentences',
                color: AppColors.mintGreen,
                selectedValue: _commLevel,
                onChanged: (v) => setState(() => _commLevel = v),
              ),
            ],
          ),
          HorizontalOptions(
            title: 'Attention Span',
            icon: Icons.timer_outlined,
            children: [
              SizedBox(
                width: ui.isMobile ? double.infinity : 420,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "${_attentionMins.round()} minutes",
                      style: TextStyle(
                        fontSize: ui.ssp(14),
                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    Slider(
                      value: _attentionMins,
                      min: 1,
                      max: 60,
                      divisions: 59,
                      activeColor: AppColors.primaryBlue,
                      onChanged: (v) {
                        setState(() {
                          _attentionMins = v;
                        });
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          HorizontalOptions(
            title: 'Social Interaction',
            icon: Icons.groups_outlined,
            children: [
              SeverityCard(
                ui: ui,
                value: 'avoids',
                title: 'Avoids',
                color: AppColors.softCoral,
                selectedValue: _socialLevel,
                onChanged: (v) => setState(() => _socialLevel = v),
              ),

              SeverityCard(
                ui: ui,
                value: 'parallel',
                title: 'Parallel',
                color: AppColors.warmYellow,
                selectedValue: _socialLevel,
                onChanged: (v) => setState(() => _socialLevel = v),
              ),

              SeverityCard(
                ui: ui,
                value: 'interactive',
                title: 'Interactive',
                color: AppColors.mintGreen,
                selectedValue: _socialLevel,
                onChanged: (v) => setState(() => _socialLevel = v),
              ),
            ],
          ),
          HorizontalOptions(
            title: 'Motor Skills',
            icon: Icons.accessibility_new_outlined,
            children: [
              SeverityCard(
                ui: ui,
                value: 'low',
                title: 'Low',
                color: AppColors.softCoral,
                selectedValue: _motorLevel,
                onChanged: (v) => setState(() => _motorLevel = v),
              ),

              SeverityCard(
                ui: ui,
                value: 'medium',
                title: 'Medium',
                color: AppColors.warmYellow,
                selectedValue: _motorLevel,
                onChanged: (v) => setState(() => _motorLevel = v),
              ),

              SeverityCard(
                ui: ui,
                value: 'age_appropriate',
                title: 'Age Appropriate',
                color: AppColors.mintGreen,
                selectedValue: _motorLevel,
                onChanged: (v) => setState(() => _motorLevel = v),
              ),
            ],
          ),
          HorizontalOptions(
            title: 'Behavior Pattern',
            icon: Icons.psychology_alt_outlined,
            children: [
              SeverityCard(
                ui: ui,
                value: 'calm',
                title: 'Calm',
                color: AppColors.mintGreen,
                selectedValue: _behaviorPat,
                onChanged: (v) => setState(() => _behaviorPat = v),
              ),

              SeverityCard(
                ui: ui,
                value: 'mixed',
                title: 'Mixed',
                color: AppColors.warmYellow,
                selectedValue: _behaviorPat,
                onChanged: (v) => setState(() => _behaviorPat = v),
              ),

              SeverityCard(
                ui: ui,
                value: 'challenging',
                title: 'Challenging',
                color: AppColors.softCoral,
                selectedValue: _behaviorPat,
                onChanged: (v) => setState(() => _behaviorPat = v),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStep5() {
    final ui = Responsive(context);
    final gap = ui.sh(ui.isMobile ? 14 : 18);

    return EnrollmentSectionCard(
      title: 'Sangat Layer - Home Context',
      icon: Icons.home_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            itemHeight: null,
            initialValue: _caregiverCtr.text.isEmpty
                ? null
                : _caregiverCtr.text,
            decoration: InputDecoration(
              labelText: 'Primary Caregiver *',
              prefixIcon: const Icon(Icons.family_restroom_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(ui.sRadius(12)),
              ),
            ),
            hint: const Text('Select Caregiver'),
            items: [
              if (_caregiverCtr.text.isNotEmpty &&
                  !const [
                    'mother',
                    'father',
                    'grandparent',
                    'guardian',
                    'other',
                  ].contains(_caregiverCtr.text))
                DropdownMenuItem(
                  value: _caregiverCtr.text,
                  child: Text(_caregiverCtr.text),
                ),
              const DropdownMenuItem(value: 'mother', child: Text('Mother')),
              DropdownMenuItem(value: 'father', child: Text('Father')),
              DropdownMenuItem(
                value: 'grandparent',
                child: Text('Grandparent'),
              ),
              DropdownMenuItem(value: 'guardian', child: Text('Guardian')),
              DropdownMenuItem(value: 'other', child: Text('Other')),
            ],
            onChanged: (value) {
              setState(() {
                _caregiverCtr.text = value ?? '';
              });
            },
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Please select a primary caregiver';
              }
              return null;
            },
          ),

          SizedBox(height: gap),

          HorizontalOptions(
            title: 'Daily Screen Time',
            icon: Icons.tv_outlined,
            children: [
              SizedBox(
                width: ui.isMobile ? double.infinity : 420,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "${_screenTime.toStringAsFixed(1)} hours/day",
                      style: TextStyle(
                        fontSize: ui.ssp(14),
                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    Slider(
                      value: _screenTime,
                      min: 0,
                      max: 12,
                      divisions: 24,
                      activeColor: AppColors.primaryBlue,
                      onChanged: (v) {
                        setState(() {
                          _screenTime = v;
                        });
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          HorizontalOptions(
            title: 'Play Type',
            icon: Icons.toys_outlined,
            children: [
              SeverityCard(
                ui: ui,
                value: 'alone',
                title: 'Alone',
                color: AppColors.softCoral,
                selectedValue: _playType,
                onChanged: (v) {
                  setState(() {
                    _playType = v;
                  });
                },
              ),

              SeverityCard(
                ui: ui,
                value: 'guided',
                title: 'Guided',
                color: AppColors.primaryBlue,
                selectedValue: _playType,
                onChanged: (v) {
                  setState(() {
                    _playType = v;
                  });
                },
              ),

              SeverityCard(
                ui: ui,
                value: 'group',
                title: 'Group',
                color: AppColors.mintGreen,
                selectedValue: _playType,
                onChanged: (v) {
                  setState(() {
                    _playType = v;
                  });
                },
              ),
            ],
          ),
          HorizontalOptions(
            title: 'Parent Involvement',
            icon: Icons.volunteer_activism_outlined,
            children: [
              SeverityCard(
                ui: ui,
                value: 'low',
                title: 'Low',
                color: AppColors.softCoral,
                selectedValue: _parentInv,
                onChanged: (v) {
                  setState(() {
                    _parentInv = v;
                  });
                },
              ),

              SeverityCard(
                ui: ui,
                value: 'medium',
                title: 'Medium',
                color: AppColors.warmYellow,
                selectedValue: _parentInv,
                onChanged: (v) {
                  setState(() {
                    _parentInv = v;
                  });
                },
              ),

              SeverityCard(
                ui: ui,
                value: 'high',
                title: 'High',
                color: AppColors.mintGreen,
                selectedValue: _parentInv,
                onChanged: (v) {
                  setState(() {
                    _parentInv = v;
                  });
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Focus areas selected in Step 6 that also have a backend therapist type
  // to assign (see `_therapyTypeMap`) — the rest stay selectable as focus
  // areas but get no therapist-assignment picker.
  List<String> get _assignableTherapyTargets =>
      _therapyTargets.where(_therapyTypeMap.containsKey).toList();

  Widget _buildStep6() {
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
            options: _therapyTargetOpts,
            selected: _therapyTargets,
            validator: _therapyTargets.isEmpty
                ? 'Select at least one therapy focus area'
                : null,
            onTap: (v) async {
              if (_therapyTargets.contains(v) &&
                  _originalAssignments.any(
                    (row) => row['therapy_type'] == _therapyTypeMap[v],
                  )) {
                final remove = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: Text('Remove $v?'),
                    content: const Text(
                      'This removes all clinicians and routine schedules for this therapy when you save.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Keep therapy'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Remove therapy'),
                      ),
                    ],
                  ),
                );
                if (remove != true || !mounted) return;
              }
              setState(() {
                if (_therapyTargets.contains(v)) {
                  _therapyTargets.remove(v);
                  _therapistAssignments.remove(v);
                  _therapistSchedules.remove(v);
                } else {
                  _therapyTargets.add(v);
                }
              });
            },
          ),

          SizedBox(height: gap),

          if (_assignableTherapyTargets.isNotEmpty) ...[
            TextButton.icon(
              onPressed: therapists.valueOrNull == null
                  ? null
                  : () => _manageAssignments(therapists.valueOrNull!),
              icon: const Icon(Icons.edit_calendar_outlined),
              label: const Text('Manage all clinicians and schedules'),
            ),
            const Text(
              'Additional clinicians and routine times are preserved when you edit the primary fields below. Use Manage all to review or change every entry.',
            ),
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
                  final sched = _therapistSchedules[target];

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
                                    value: _therapistAssignments[target],
                                    onChanged: (value) {
                                      setState(() {
                                        _therapistAssignments[target] = value;

                                        _therapistSchedules.putIfAbsent(
                                          target,
                                          () => const ScheduleEntry(
                                            enrollmentMode: 'offline',
                                            days: [],
                                            fromTime: '09:00',
                                            toTime: '10:00',
                                          ),
                                        );
                                      });
                                    },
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
                                      value: _therapistAssignments[target],
                                      onChanged: (value) {
                                        setState(() {
                                          _therapistAssignments[target] = value;

                                          _therapistSchedules.putIfAbsent(
                                            target,
                                            () => const ScheduleEntry(
                                              enrollmentMode: 'offline',
                                              days: [],
                                              fromTime: '09:00',
                                              toTime: '10:00',
                                            ),
                                          );
                                        });
                                      },
                                    ),
                                  ),
                                ],
                              ),

                        if (_therapistAssignments[target] != null) ...[
                          SizedBox(height: gap),

                          SchedulePicker(
                            target: target,
                            schedule: sched,
                            required: _therapistAssignments[target] != null,
                            dayLabels: _dayLabels,
                            dayFullNames: _dayFullNames,
                            onChanged: (days, fromTime, toTime) {
                              final current = _therapistSchedules[target];

                              setState(() {
                                _therapistSchedules[target] = ScheduleEntry(
                                  enrollmentMode:
                                      current?.enrollmentMode ?? 'offline',
                                  days: days,
                                  fromTime: fromTime ?? '09:00',
                                  toTime: toTime ?? '10:00',
                                );
                              });
                            },
                          ),

                          SizedBox(height: gap),

                          DropdownButtonFormField<String>(
                            isExpanded: true,
                            itemHeight: null,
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

                              final current = _therapistSchedules[target];
                              if (current == null) return;

                              setState(() {
                                _therapistSchedules[target] = ScheduleEntry(
                                  enrollmentMode: value,
                                  days: current.days,
                                  fromTime: current.fromTime,
                                  toTime: current.toTime,
                                );
                              });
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
              if (!_assignmentPayload().any(
                (row) => available.any((u) => u.id == row['therapist_id']),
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
            options: _goalOpts,
            selected: _goalPriorities,
            validator: _goalPriorities.isEmpty
                ? 'Select at least one goal'
                : null,
            onTap: (v) {
              setState(() {
                if (_goalPriorities.contains(v)) {
                  _goalPriorities.remove(v);
                } else if (_goalPriorities.length < 3) {
                  _goalPriorities.add(v);
                }
              });
            },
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
                      '${_timeline.round()} months',
                      style: TextStyle(
                        fontSize: ui.ssp(14),
                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    Slider(
                      value: _timeline,
                      min: 1,
                      max: 24,
                      divisions: 23,
                      activeColor: AppColors.primaryBlue,
                      onChanged: (value) {
                        setState(() {
                          _timeline = value;
                        });
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),

          Divider(height: ui.sh(24)),

          // const SectionTitle(
          //   text: 'Consent Record',
          //   icon: Icons.verified_user_outlined,
          // ),
          SizedBox(height: gap),
          HorizontalOptions(
            title: 'Consent Information',
            icon: Icons.verified_user_outlined,
            children: [
              SizedBox(
                width: ui.isMobile ? double.infinity : 320,
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  itemHeight: null,
                  initialValue: _consentByCtr.text.isEmpty
                      ? null
                      : _consentByCtr.text,
                  decoration: InputDecoration(
                    labelText: 'Consent Given By *',
                    prefixIcon: const Icon(Icons.person_outline),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(ui.sRadius(6)),
                    ),
                  ),
                  hint: const Text('Select'),
                  items: [
                    if (_consentByCtr.text.isNotEmpty &&
                        !const [
                          'Mother',
                          'Father',
                          'Guardian',
                          'Grandparent',
                          'Other',
                        ].contains(_consentByCtr.text))
                      DropdownMenuItem(
                        value: _consentByCtr.text,
                        child: Text(_consentByCtr.text),
                      ),
                    const DropdownMenuItem(
                      value: 'Mother',
                      child: Text('Mother'),
                    ),
                    DropdownMenuItem(value: 'Father', child: Text('Father')),
                    DropdownMenuItem(
                      value: 'Guardian',
                      child: Text('Guardian'),
                    ),
                    DropdownMenuItem(
                      value: 'Grandparent',
                      child: Text('Grandparent'),
                    ),
                    DropdownMenuItem(value: 'Other', child: Text('Other')),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _consentByCtr.text = value ?? '';
                    });
                  },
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

          // `CheckboxListTile` paints its own background/ink splash on the
          // nearest `Material` ancestor — that's the Scaffold's own
          // Material (`AppColors.background`), one color removed from the
          // `EnrollmentSectionCard` container this actually sits inside
          // (`AppColors.surface`). Flutter's own debug check
          // ("ListTile background color or ink splashes may be invisible")
          // flags exactly this mismatch. Wrapping in a `Material` matching
          // the card's real background gives it the right surface to paint
          // on.
          Material(
            color: AppColors.surface,
            child: CheckboxListTile(
              value: _consentGiven,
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
              onChanged: (value) {
                setState(() {
                  _consentGiven = value ?? false;
                });
              },
            ),
          ),

          Material(
            color: AppColors.surface,
            child: CheckboxListTile(
              value: _allowExternalAi,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text(
                'Guardian allows child information to be sent to the external AI provider for plan assistance (optional).',
              ),
              onChanged: (value) =>
                  setState(() => _allowExternalAi = value ?? false),
            ),
          ),
          if (!_consentGiven)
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
}
