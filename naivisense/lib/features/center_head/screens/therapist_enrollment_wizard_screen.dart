import '../../../shared/widgets/form_error_summary.dart';
import 'package:naivisense/shared/widgets/form_draft_guard.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:naivisense/core/utils/calendar_date.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import '../../../data/services/therapist_document.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/features/center_head/widgets/compact_enrollment_field_theme.dart';
import 'package:naivisense/features/center_head/widgets/step1.dart';
import 'package:naivisense/features/center_head/widgets/step2_professional_qualifications.dart';
import 'package:naivisense/features/center_head/widgets/step3_specialization.dart';
import 'package:naivisense/features/center_head/widgets/step4_availability.dart';
import 'package:naivisense/features/center_head/widgets/step6_documents.dart';
import 'package:naivisense/features/center_head/widgets/step_indicator.dart';
import 'package:naivisense/features/center_head/widgets/step_navigation_buttons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/repositories/users_repository.dart';
import '../providers/therapist_enrollment_provider.dart';

class TherapistEnrollmentWizardScreen extends ConsumerStatefulWidget {
  // When present, the screen edits this existing therapist instead of
  // enrolling a new one — every field across all 5 steps is prefilled
  // from their real account + `TherapistProfile` (see `_loadExisting`),
  // and the final step's button calls `PATCH /users/:id` instead of
  // `POST /users/therapists`.
  final String? existingTherapistId;

  const TherapistEnrollmentWizardScreen({super.key, this.existingTherapistId});

  bool get isEditing => existingTherapistId != null;

  @override
  ConsumerState<TherapistEnrollmentWizardScreen> createState() =>
      _TherapistEnrollmentWizardScreenState();
}

class _TherapistEnrollmentWizardScreenState
    extends ConsumerState<TherapistEnrollmentWizardScreen> {
  final _draft = FormDraftController();
  Map<String, dynamic> _captureDraft() => {
    '_step': _step,
    '_dob': _dob?.toIso8601String(),
    '_nameCtr': _nameCtr.text,
    '_phoneCtr': _phoneCtr.text,
    '_emailCtr': _emailCtr.text,
    '_qualCtr': _qualCtr.text,
    '_licenseCtr': _licenseCtr.text,
    '_orgCtr': _orgCtr.text,
    '_certCtr': _certCtr.text,
    '_completePhone': _completePhone,
    '_gender': _gender,
    '_workplaceType': _workplaceType,
    '_identityProofType': _identityProofType,
    '_yearsExp': _yearsExp,
    '_sessionDuration': _sessionDuration,
    '_therapyMethods': _therapyMethods.toList(),
    '_conditionsHandled': _conditionsHandled.toList(),
    '_ageGroups': _ageGroups.toList(),
    '_certifications': _certifications.toList(),
    '_slots': [
      for (final slot in _availableSlots)
        {
          'day': slot.day,
          'mode': slot.mode,
          'fh': slot.fromTime.hour,
          'fm': slot.fromTime.minute,
          'th': slot.toTime.hour,
          'tm': slot.toTime.minute,
        },
    ],
  };
  void _restoreDraft(Map<String, dynamic> data) {
    setState(() {
      _step = (data['_step'] as num? ?? 0).toInt();
      _dob = DateTime.tryParse(data['_dob']?.toString() ?? '');
      _nameCtr.text = data['_nameCtr']?.toString() ?? '';
      _phoneCtr.text = data['_phoneCtr']?.toString() ?? '';
      _emailCtr.text = data['_emailCtr']?.toString() ?? '';
      _qualCtr.text = data['_qualCtr']?.toString() ?? '';
      _licenseCtr.text = data['_licenseCtr']?.toString() ?? '';
      _orgCtr.text = data['_orgCtr']?.toString() ?? '';
      _certCtr.text = data['_certCtr']?.toString() ?? '';
      _completePhone = data['_completePhone'] as String? ?? _completePhone;
      _gender = data['_gender'] as String? ?? _gender;
      _workplaceType = data['_workplaceType'] as String? ?? _workplaceType;
      _identityProofType =
          data['_identityProofType'] as String? ?? _identityProofType;
      _yearsExp = (data['_yearsExp'] as num? ?? _yearsExp).toInt();
      _sessionDuration = (data['_sessionDuration'] as num? ?? _sessionDuration)
          .toDouble();
      _therapyMethods
        ..clear()
        ..addAll(
          (data['_therapyMethods'] as List? ?? []).map(
            (value) => value.toString(),
          ),
        );
      _conditionsHandled
        ..clear()
        ..addAll(
          (data['_conditionsHandled'] as List? ?? []).map(
            (value) => value.toString(),
          ),
        );
      _ageGroups
        ..clear()
        ..addAll(
          (data['_ageGroups'] as List? ?? []).map((value) => value.toString()),
        );

      _certifications
        ..clear()
        ..addAll(
          (data['_certifications'] as List? ?? []).map(
            (value) => value.toString(),
          ),
        );

      _availableSlots
        ..clear()
        ..addAll(
          (data['_slots'] as List? ?? []).map(
            (slot) => TherapistSlotDraft(
              day: slot['day'] as int,
              mode: slot['mode'] as String? ?? 'offline',
              fromTime: TimeOfDay(
                hour: slot['fh'] as int,
                minute: slot['fm'] as int,
              ),
              toTime: TimeOfDay(
                hour: slot['th'] as int,
                minute: slot['tm'] as int,
              ),
            ),
          ),
        );
    });
  }

  int _step = 0;
  final _formKeys = List.generate(5, (_) => GlobalKey<FormState>());

  final _nameCtr = TextEditingController();
  final _phoneCtr = TextEditingController();
  // Same "keep the complete number from the field's own onChanged, don't
  // read the raw controller text" pattern Login uses — `phoneCtr.text`
  // alone would just be the national number typed, not the country code
  // `IntlPhoneField` prefixes it with.
  String _completePhone = '';
  final _emailCtr = TextEditingController();
  // Passwords stay in memory and are deliberately excluded from saved drafts.
  final _passwordCtr = TextEditingController();
  DateTime? _dob;
  String _gender = 'male';

  final _qualCtr = TextEditingController();
  final _licenseCtr = TextEditingController();
  final _orgCtr = TextEditingController();
  final _certCtr = TextEditingController();
  int _yearsExp = 0;
  String _workplaceType = 'clinic';
  final _certifications = <String>[];

  final _therapyMethods = <String>{};
  final _conditionsHandled = <String>{};
  final _ageGroups = <String>{};

  final _availableSlots = <TherapistSlotDraft>[];

  double _sessionDuration = 45;

  String _identityProofType = 'aadhar';
  XFile? _profilePhoto;
  XFile? _degreeCert;
  XFile? _identityProof;
  // preview bytes
  Uint8List? _profileBytes;
  Uint8List? _degreeBytes;
  Uint8List? _identityBytes;

  bool _loadingExisting = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted)
        ref
            .read(therapistEnrollmentProvider.notifier)
            .beginForm(widget.existingTherapistId);
    });
    if (widget.isEditing) _loadExisting();
  }

  TimeOfDay _parseTime(String hhmm, TimeOfDay fallback) {
    final parts = hhmm.split(':');
    if (parts.length != 2) return fallback;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return fallback;
    return TimeOfDay(hour: h, minute: m);
  }

  Future<void> _loadExisting() async {
    setState(() => _loadingExisting = true);
    try {
      final raw = await ref
          .read(usersRepositoryProvider)
          .getUserRaw(widget.existingTherapistId!);
      final profile = (raw['profile'] as Map<String, dynamic>?) ?? const {};

      _nameCtr.text = raw['name'] as String? ?? '';
      _completePhone = raw['phone'] as String? ?? '';
      _emailCtr.text = raw['email'] as String? ?? '';

      final dobStr = profile['dob'] as String?;
      _dob = dobStr != null ? DateTime.tryParse(dobStr) : null;
      _gender = profile['gender'] as String? ?? _gender;

      _qualCtr.text = profile['qualification'] as String? ?? '';
      _licenseCtr.text = profile['license_number'] as String? ?? '';
      _orgCtr.text = profile['organization_name'] as String? ?? '';
      _yearsExp = (profile['years_experience'] as num?)?.toInt() ?? 0;
      _workplaceType = profile['workplace_type'] as String? ?? _workplaceType;
      _sessionDuration =
          (profile['session_duration'] as num?)?.toDouble() ?? _sessionDuration;
      _identityProofType =
          profile['identity_proof_type'] as String? ?? _identityProofType;

      _certifications
        ..clear()
        ..addAll(
          (profile['certifications'] as List?)?.map((e) => e.toString()) ??
              const [],
        );
      _therapyMethods
        ..clear()
        ..addAll(
          (profile['therapy_methods'] as List?)?.map((e) => e.toString()) ??
              const [],
        );
      _conditionsHandled
        ..clear()
        ..addAll(
          (profile['conditions_handled'] as List?)?.map((e) => e.toString()) ??
              const [],
        );
      _ageGroups
        ..clear()
        ..addAll(
          (profile['age_groups'] as List?)?.map((e) => e.toString()) ??
              const [],
        );

      final slots =
          (profile['booking_availability'] as List?) ??
          (profile['available_slots'] as List?) ??
          const [];
      {
        _availableSlots
          ..clear()
          ..addAll(
            slots.map((s) {
              final m = s as Map<String, dynamic>;
              return TherapistSlotDraft(
                day: (m['day'] as num?)?.toInt() ?? 1,
                mode: m['mode'] as String? ?? 'offline',
                fromTime: _parseTime(
                  m['from_time'] as String? ?? '',
                  const TimeOfDay(hour: 9, minute: 0),
                ),
                toTime: _parseTime(
                  m['to_time'] as String? ?? '',
                  const TimeOfDay(hour: 17, minute: 0),
                ),
              );
            }),
          );
      }
    } catch (e) {
      _loadError = ErrorHandlerService.handle(e).message;
    } finally {
      if (mounted) setState(() => _loadingExisting = false);
    }
  }

  static const _genderOpts = ['male', 'female', 'other'];

  static const _therapyMethodOpts = [
    'Speech Therapy',
    'Occupational Therapy',
    'ABA',
    'Special Education',
    'Physical Therapy',
    'Behavioral Therapy',
    'Social Skills Training',
    'Sensory Integration',
    'Play Therapy',
  ];
  static const _conditionOpts = [
    'ASD',
    'ADHD',
    'CP',
    'Down Syndrome',
    'Speech Delay',
    'Dyslexia',
    'Sensory Processing',
    'Global Delay',
    'Learning Disability',
  ];
  static const _ageGroupOpts = [
    '0–3 years',
    '3–6 years',
    '6–12 years',
    '12+ years',
  ];

  static const _workplaceOpts = ['clinic', 'hospital', 'freelance', 'ngo'];
  static const _proofTypeOpts = [
    'aadhar',
    'pan',
    'passport',
    'driving_license',
  ];

  static const _stepTitles = [
    'Identity',
    'Qualifications',
    'Specialization',
    'Availability',
    'Documents',
  ];

  @override
  void dispose() {
    _nameCtr.dispose();
    _phoneCtr.dispose();
    _emailCtr.dispose();
    _passwordCtr.dispose();
    _qualCtr.dispose();
    _licenseCtr.dispose();
    _orgCtr.dispose();
    _certCtr.dispose();
    super.dispose();
  }

  void _next() {
    final invalid = _formKeys[_step].currentState?.validateGranularly();
    if (invalid != null && invalid.isNotEmpty) {
      Scrollable.ensureVisible(invalid.first.context, alignment: .1);
      return;
    }
    if (_step == 3 &&
        _availableSlots.any(
          (slot) =>
              slot.fromTime.hour * 60 + slot.fromTime.minute >=
              slot.toTime.hour * 60 + slot.toTime.minute,
        )) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Each availability slot must end after its start time.',
          ),
        ),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    if (_step == 4) {
      if (!widget.isEditing &&
          (_passwordCtr.text.runes.length < 12 ||
              _passwordCtr.text.runes.length > 128)) {
        setState(() => _step = 0);
        _scrollToStep();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Enter an initial password in Personal Details before enrolling.',
            ),
          ),
        );
        return;
      }
      widget.isEditing ? _submitEdit() : _submit();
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

  void _addSlot() {
    setState(() {
      _availableSlots.add(
        const TherapistSlotDraft(
          day: 1,
          fromTime: TimeOfDay(hour: 9, minute: 0),
          toTime: TimeOfDay(hour: 17, minute: 0),
        ),
      );
    });
  }

  void _removeSlot(int index) {
    setState(() => _availableSlots.removeAt(index));
  }

  void _updateSlotDay(int index, int day) {
    setState(
      () => _availableSlots[index] = _availableSlots[index].copyWith(day: day),
    );
  }

  void _updateSlotFromTime(int index, TimeOfDay time) {
    setState(
      () => _availableSlots[index] = _availableSlots[index].copyWith(
        fromTime: time,
      ),
    );
  }

  void _updateSlotToTime(int index, TimeOfDay time) {
    setState(
      () => _availableSlots[index] = _availableSlots[index].copyWith(
        toTime: time,
      ),
    );
  }

  Map<String, dynamic> _buildPayload() {
    return {
      'name': _nameCtr.text.trim(),
      'phone': _completePhone,
      if (!widget.isEditing) 'password': _passwordCtr.text,
      if (_emailCtr.text.isNotEmpty) 'email': _emailCtr.text.trim(),
      if (_dob != null) 'dob': calendarDate(_dob!),
      'gender': _gender,
      'qualification': _qualCtr.text.trim(),
      if (_licenseCtr.text.isNotEmpty)
        'license_number': _licenseCtr.text.trim(),
      'years_experience': _yearsExp,
      'certifications': _certifications,
      'workplace_type': _workplaceType,
      if (_orgCtr.text.isNotEmpty) 'organization_name': _orgCtr.text.trim(),
      'conditions_handled': _conditionsHandled.toList(),
      'therapy_methods': _therapyMethods.toList(),
      'age_groups': _ageGroups.toList(),
      'available_days': _availableSlots.map((slot) => slot.day).toSet().toList()
        ..sort(),
      'session_modes': _availableSlots
          .map((slot) => slot.mode)
          .toSet()
          .toList(),
      'session_duration': _sessionDuration.round(),
      'identity_proof_type': _identityProofType,
      // Real backend-required field the wizard used to omit entirely —
      // see step4_availability.dart's doc comment. `mail_credentials`
      // (previously sent here too) was removed from both this payload
      // and EnrollTherapistSchema: it was never read by any mail-sending
      // code — real SMTP is set up once per Centre at Centre Head
      // enrollment time, not per therapist.
      'available_slots': _availableSlots
          .map(
            (s) => {
              'day': s.day,
              if (s.mode != 'offline') 'mode': s.mode,
              'from_time': TherapistSlotDraft.formatTime(s.fromTime),
              'to_time': TherapistSlotDraft.formatTime(s.toTime),
            },
          )
          .toList(),
    };
  }

  void _reviewServerFields() {
    final fields = ref.read(therapistEnrollmentProvider).validationFields;
    final steps = {
      'name': 0,
      'phone': 0,
      'email': 0,
      'password': 0,
      'dob': 0,
      'gender': 0,
      'qualification': 1,
      'license_number': 1,
      'organization_name': 1,
      'certifications': 1,
      'years_experience': 1,
      'workplace_type': 1,
      'conditions_handled': 2,
      'therapy_methods': 2,
      'age_groups': 2,
      'available_slots': 3,
      'available_days': 3,
      'session_modes': 3,
      'session_duration': 3,
      'identity_proof_type': 4,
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
    final ok = await ref
        .read(therapistEnrollmentProvider.notifier)
        .submit(
          data: _buildPayload(),
          profilePhoto: _profilePhoto,
          degreeCert: _degreeCert,
          identityProof: _identityProof,
        );
    if (!ok && mounted) _reviewServerFields();
    if (ok && mounted) {
      _passwordCtr.clear();
      final warning = ref.read(therapistEnrollmentProvider).error;
      if (warning != null && mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(warning),
            duration: const Duration(seconds: 10),
          ),
        );
      if (warning == null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Therapist enrolled. Share their phone number and initial password privately.',
            ),
          ),
        );
      }
      if (mounted) {
        _draft.completed = true;
        Navigator.pop(context);
      }
    }
  }

  Future<void> _submitEdit() async {
    final notifier = ref.read(therapistEnrollmentProvider.notifier);
    final ok =
        ref.read(therapistEnrollmentProvider).pendingDocumentTypes.isNotEmpty
        ? await notifier.retryDocuments(
            id: widget.existingTherapistId!,
            profilePhoto: _profilePhoto,
            degreeCert: _degreeCert,
            identityProof: _identityProof,
          )
        : await notifier.update(
            id: widget.existingTherapistId!,
            data: _buildPayload(),
            profilePhoto: _profilePhoto,
            degreeCert: _degreeCert,
            identityProof: _identityProof,
          );
    if (!ok && mounted) _reviewServerFields();
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Therapist updated'),
          backgroundColor: AppColors.mintGreen,
        ),
      );
      _draft.completed = true;
      Navigator.pop(context);
    }
  }

  void _removeDocument(String kind) {
    if (ref.read(therapistEnrollmentProvider).loading) return;
    ref.read(therapistEnrollmentProvider.notifier).discardPendingDocument(kind);
    setState(() {
      switch (kind) {
        case 'photo':
          _profilePhoto = null;
          _profileBytes = null;
        case 'degree':
          _degreeCert = null;
          _degreeBytes = null;
        case 'identity':
          _identityProof = null;
          _identityBytes = null;
      }
    });
  }

  Future<void> _pickImage(String field) async {
    if (ref.read(therapistEnrollmentProvider).loading) return;
    try {
      XFile? file;
      if (field == 'photo') {
        file = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          imageQuality: 85,
        );
      } else {
        final selected = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
          withData: kIsWeb,
        );
        if (selected != null) {
          if (selected.files.single.size > 10 * 1024 * 1024) {
            throw const AppException(
              'Each document must be at most 10 MB.',
              code: 'FILE_TOO_LARGE',
            );
          }
          file = selected.xFiles.single;
        }
      }
      if (file == null) return;
      final document = await prepareTherapistDocument(
        file,
        photo: field == 'photo',
      );
      if (!mounted || ref.read(therapistEnrollmentProvider).loading) return;
      setState(() {
        switch (field) {
          case 'photo':
            _profilePhoto = file;
            _profileBytes = document.bytes;
          case 'degree':
            _degreeCert = file;
            _degreeBytes = document.bytes;
          case 'identity':
            _identityProof = file;
            _identityBytes = document.bytes;
        }
      });
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ErrorHandlerService.handle(error).message)),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(therapistEnrollmentProvider);
    final r = Responsive(context);

    return FormDraftGuard(
      draftKey: 'staff-enrollment:${widget.existingTherapistId ?? 'new'}',
      controller: _draft,
      capture: _captureDraft,
      restore: _restoreDraft,
      ready: !_loadingExisting && _loadError == null,
      child: Scaffold(
        backgroundColor: AppColors.background,

        appBar: AppBar(
          backgroundColor: AppColors.surface,
          elevation: 0,

          title: Text(
            widget.isEditing ? 'Edit Therapist' : 'Enroll New Therapist',
            style: TextStyle(
              fontSize: r.sp(18, tablet: 20, desktop: 22),
              fontWeight: FontWeight.w600,
            ),
          ),

          leading: IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close),
            iconSize: r.icon(24),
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
                    'Failed to load therapist: $_loadError',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : SafeArea(
                child: Column(
                  children: [
                    /// Step Indicator
                    StepIndicator(currentStep: _step, stepTitles: _stepTitles),

                    /// Form
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: r.formWidth),
                          child: SingleChildScrollView(
                            padding: EdgeInsets.symmetric(
                              horizontal: r.horizontalPadding,
                              vertical: r.value(
                                mobile: 12,
                                tablet: 14,
                                desktop: 16,
                              ),
                            ),
                            child: CompactEnrollmentFieldTheme(
                              child: Form(
                                key: _formKeys[_step],
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (state.error != null)
                                      FormErrorSummary(
                                        message: state.error!,
                                        onReview: _reviewServerFields,
                                      ),
                                    _buildCurrentStep(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    /// Navigation Buttons
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: r.horizontalPadding,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: r.formWidth),
                        child: StepNavigationButtons(
                          step: _step,
                          totalSteps: _stepTitles.length,
                          loading: state.loading,
                          backDisabled: state.pendingDocumentTypes.isNotEmpty,
                          onBack: _back,
                          onNext: _next,
                          finalLabel: state.pendingDocumentTypes.isNotEmpty
                              ? 'Retry failed documents'
                              : widget.isEditing
                              ? 'Save Changes'
                              : 'Enroll Therapist',
                        ),
                      ),
                    ),

                    SizedBox(
                      height: MediaQuery.paddingOf(context).bottom == 0
                          ? r.h(12)
                          : MediaQuery.paddingOf(context).bottom,
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildCurrentStep() {
    final state = ref.watch(therapistEnrollmentProvider);
    return switch (_step) {
      0 => TherapistStep1(
        nameController: _nameCtr,
        phoneController: _phoneCtr,
        onPhoneChanged: (value) => _completePhone = value,
        emailController: _emailCtr,
        passwordController: _passwordCtr,
        validationFields: ref
            .watch(therapistEnrollmentProvider)
            .validationFields,
        onInputChanged: () =>
            ref.read(therapistEnrollmentProvider.notifier).clearError(),
        dob: _dob,
        onDobChanged: (date) {
          setState(() {
            _dob = date;
          });
        },
        gender: _gender,
        genderOptions: _genderOpts,
        onGenderChanged: (value) {
          setState(() {
            _gender = value;
          });
        },
        ageYears: _ageYears,
        isEditing: widget.isEditing,
        initialPhone: _completePhone.isNotEmpty ? _completePhone : null,
      ),
      1 => Step2ProfessionalQualifications(
        qualificationController: _qualCtr,
        licenseController: _licenseCtr,
        organizationController: _orgCtr,
        certificationController: _certCtr,

        yearsExperience: _yearsExp,
        onYearsChanged: (value) => setState(() => _yearsExp = value.round()),

        workplaceOptions: _workplaceOpts,
        workplaceType: _workplaceType,
        onWorkplaceChanged: (value) => setState(() => _workplaceType = value),

        certifications: _certifications,

        onAddCertification: () {
          final value = _certCtr.text.trim();
          if (value.isNotEmpty) {
            setState(() {
              _certifications.add(value);
              _certCtr.clear();
            });
          }
        },

        onRemoveCertification: (value) {
          setState(() {
            _certifications.remove(value);
          });
        },
      ),
      2 => Step3Specialization(
        therapyMethodOptions: _therapyMethodOpts,
        therapyMethods: _therapyMethods,
        onTherapyMethodTap: (value) => setState(() {
          _therapyMethods.contains(value)
              ? _therapyMethods.remove(value)
              : _therapyMethods.add(value);
        }),

        conditionOptions: _conditionOpts,
        conditionsHandled: _conditionsHandled,
        onConditionTap: (value) => setState(() {
          _conditionsHandled.contains(value)
              ? _conditionsHandled.remove(value)
              : _conditionsHandled.add(value);
        }),

        ageGroupOptions: _ageGroupOpts,
        ageGroups: _ageGroups,
        onAgeGroupTap: (value) => setState(() {
          _ageGroups.contains(value)
              ? _ageGroups.remove(value)
              : _ageGroups.add(value);
        }),
      ),
      3 => Step4Availability(
        slots: _availableSlots,
        onAddSlot: _addSlot,
        onRemoveSlot: _removeSlot,
        onSlotDayChanged: _updateSlotDay,
        onSlotModeChanged: (index, mode) => setState(
          () => _availableSlots[index] = _availableSlots[index].copyWith(
            mode: mode,
          ),
        ),
        onSlotFromTimeChanged: _updateSlotFromTime,
        onSlotToTimeChanged: _updateSlotToTime,

        sessionDuration: _sessionDuration,
        onDurationChanged: (v) => setState(() => _sessionDuration = v),
      ),
      _ => Step6Documents(
        enabled: !state.loading,
        pendingDocumentTypes: state.pendingDocumentTypes,
        editing: widget.isEditing,
        profileName: _profilePhoto?.name,
        degreeName: _degreeCert?.name,
        identityName: _identityProof?.name,
        onProfileRemove: () => _removeDocument('photo'),
        onDegreeRemove: () => _removeDocument('degree'),
        onIdentityRemove: () => _removeDocument('identity'),
        profileBytes: _profileBytes,
        degreeBytes: _degreeBytes,
        identityBytes: _identityBytes,

        onProfileTap: () => _pickImage('photo'),
        onDegreeTap: () => _pickImage('degree'),
        onIdentityTap: () => _pickImage('identity'),

        proofTypeOptions: _proofTypeOpts,
        identityProofType: _identityProofType,
        onProofTypeChanged: (v) => setState(() => _identityProofType = v),
      ),
    };
  }

  int _ageYears(DateTime dob) {
    final now = DateTime.now();
    int years = now.year - dob.year;
    if (now.month < dob.month ||
        (now.month == dob.month && now.day < dob.day)) {
      years--;
    }
    return years;
  }
}
