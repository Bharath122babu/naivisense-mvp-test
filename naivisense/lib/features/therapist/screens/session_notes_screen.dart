import '../../auth/providers/auth_provider.dart';
import 'dart:async';
import '../../../data/services/api_service.dart';
import '../../../data/services/error_handler_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/features/therapist/widgets/mood_selector.dart';
import 'package:naivisense/features/therapist/widgets/session_activities_selector.dart';
import 'package:naivisense/features/therapist/widgets/session_notes_header.dart';
import 'package:naivisense/features/therapist/widgets/session_observations_section.dart';
import 'package:naivisense/features/therapist/widgets/session_title.dart';
import 'package:naivisense/features/therapist/widgets/skill_scores_section.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/session.dart';
import '../../../shared/widgets/app_button.dart';
import '../providers/therapist_provider.dart';

class SessionNotesScreen extends ConsumerStatefulWidget {
  final SessionModel session;
  final String childName;
  final SessionNotes? existingNotes;

  const SessionNotesScreen({
    super.key,
    required this.session,
    required this.childName,
    this.existingNotes,
  });
  bool get isEditing => existingNotes != null;

  @override
  ConsumerState<SessionNotesScreen> createState() => _SessionNotesScreenState();
}

class _SessionNotesScreenState extends ConsumerState<SessionNotesScreen> {
  String _mood = 'Not recorded';
  int? _attentionScore;
  int? _communicationScore;
  int? _motorScore;
  int? _behaviorScore;
  var _activities = <String>{};
  final _whatWorkedCtr = TextEditingController();
  final _whatDidntCtr = TextEditingController();
  final _homeworkCtr = TextEditingController();

  final _privateCtr = TextEditingController();
  final _observationsCtr = TextEditingController();
  final _progressCtr = TextEditingController();
  final _behaviorCtr = TextEditingController();
  final _resolutionCtr = TextEditingController();
  bool _followUp = false,
      _publish = true,
      _dirty = false,
      _restoring = true,
      _submitting = false;
  String? _actorId;
  String? _draftVersion;
  String? _sessionEditVersion;
  Timer? _timer;
  Future<void> _draftTail = Future.value();
  String? _draftMessage;
  Map<String, dynamic> _payload() => {
    'mood': _mood == 'Not recorded' ? null : _mood,
    'attention_score': _attentionScore,
    'communication_score': _communicationScore,
    'motor_score': _motorScore,
    'behavior_score': _behaviorScore,
    'activities': _activities.toList(),
    'what_worked': _whatWorkedCtr.text.trim(),
    'what_didnt_work': _whatDidntCtr.text.trim(),
    'homework': _homeworkCtr.text.trim(),
    'notes': _privateCtr.text.trim(),
    'observations': _observationsCtr.text.trim(),
    'progress_log': _progressCtr.text.trim(),
    'tantrums_observed': _behaviorCtr.text.trim(),
    'resolution_notes': _resolutionCtr.text.trim(),
    'follow_up_required': _followUp,
    'publish_to_parent': _publish,
  };
  void _edit(VoidCallback change) {
    setState(change);
    _changed();
  }

  void _changed() {
    if (_restoring || _submitting) return;
    setState(() => _dirty = true);
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 900), _saveDraft);
  }

  Future<void> _saveDraft() {
    final data = _payload();
    final api = ref.read(apiServiceProvider);
    _draftTail = _draftTail.then((_) async {
      try {
        if (!mounted ||
            ref.read(authProvider).valueOrNull?.user?.id != _actorId)
          return;
        final response = await api.put(
          '/sessions/${widget.session.id}/note-draft',
          data: {
            ...data,
            'expected_draft_version': _draftVersion ?? 'none',
            'expected_edit_version': _sessionEditVersion,
          },
        );
        if (!mounted ||
            ref.read(authProvider).valueOrNull?.user?.id != _actorId)
          return;
        _draftVersion = response.data['draft_version'] as String;
        if (mounted) setState(() => _draftMessage = 'Draft saved privately');
      } catch (e) {
        if (mounted)
          setState(
            () => _draftMessage =
                'Draft not saved: ${ErrorHandlerService.handle(e).message}',
          );
      }
    });
    return _draftTail;
  }

  Future<void> _restoreDraft() async {
    try {
      final response = await ref
          .read(apiServiceProvider)
          .get('/sessions/${widget.session.id}/note-draft')
          .timeout(const Duration(seconds: 10));
      if (!mounted || ref.read(authProvider).valueOrNull?.user?.id != _actorId)
        return;
      _draftVersion = response.data['draft_version'] as String;
      final data = response.data['data'] as Map<String, dynamic>?;
      if (data != null && mounted) {
        _sessionEditVersion =
            data['expected_edit_version'] as String? ?? _sessionEditVersion;
        _mood = data['mood'] as String? ?? 'Not recorded';
        _attentionScore = data['attention_score'] as int?;
        _communicationScore = data['communication_score'] as int?;
        _motorScore = data['motor_score'] as int?;
        _behaviorScore = data['behavior_score'] as int?;
        _activities = (data['activities'] as List? ?? [])
            .map((e) => e.toString())
            .toSet();
        _whatWorkedCtr.text = data['what_worked'] as String? ?? '';
        _whatDidntCtr.text = data['what_didnt_work'] as String? ?? '';
        _homeworkCtr.text = data['homework'] as String? ?? '';
        _privateCtr.text = data['notes'] as String? ?? '';
        _observationsCtr.text = data['observations'] as String? ?? '';
        _progressCtr.text = data['progress_log'] as String? ?? '';
        _behaviorCtr.text = data['tantrums_observed'] as String? ?? '';
        _resolutionCtr.text = data['resolution_notes'] as String? ?? '';
        _followUp = data['follow_up_required'] == true;
        _publish = data['publish_to_parent'] != false;
        _dirty = true;
        _draftMessage = 'Recovered your private draft';
      }
    } catch (e) {
      if (mounted)
        _draftMessage =
            'Draft recovery unavailable. Retry saving your draft before leaving.';
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _leave() async {
    if (_submitting) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave session notes?'),
        content: const Text(
          'Keep your private draft to continue later, or discard your unsaved changes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Stay'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep draft'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == null) return;
    _timer?.cancel();
    await _draftTail;
    try {
      if (discard) {
        await ref
            .read(apiServiceProvider)
            .delete(
              '/sessions/${widget.session.id}/note-draft',
              ifMatch: _draftVersion ?? 'none',
            );
      } else {
        await _saveDraft();
        if (_draftMessage?.startsWith('Draft not saved') == true) return;
      }
    } catch (e) {
      if (mounted)
        setState(() => _draftMessage = ErrorHandlerService.handle(e).message);
      return;
    }
    if (mounted) {
      setState(() => _dirty = false);
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  void initState() {
    super.initState();
    _actorId = ref.read(authProvider).valueOrNull?.user?.id;

    _sessionEditVersion = widget.session.editVersion;
    _publish = widget.session.notesPublished;
    final notes = widget.existingNotes;

    if (notes != null) {
      _mood = notes.mood;

      _attentionScore = notes.attentionScore;
      _communicationScore = notes.communicationScore;
      _motorScore = notes.motorScore;
      _behaviorScore = notes.behaviorScore;

      _activities = notes.activities.toSet();

      _whatWorkedCtr.text = notes.whatWorked ?? '';
      _whatDidntCtr.text = notes.whatDidntWork ?? '';
      _homeworkCtr.text = notes.homework ?? '';
      _privateCtr.text = notes.summary ?? '';
      _observationsCtr.text = notes.observations ?? '';
      _progressCtr.text = notes.progressLog ?? '';
      _behaviorCtr.text = notes.tantrums ?? '';
      _resolutionCtr.text = notes.resolutionNotes ?? '';
      _followUp = notes.followUpRequired;
    }
    for (final controller in [
      _whatWorkedCtr,
      _whatDidntCtr,
      _homeworkCtr,
      _privateCtr,
      _observationsCtr,
      _progressCtr,
      _behaviorCtr,
      _resolutionCtr,
    ]) {
      controller.addListener(_changed);
    }
    Future.microtask(_restoreDraft);
  }

  // 'Sad' and 'Excited' use bespoke shades with no equivalent in
  // AppColors; 'Calm' and 'Happy' previously duplicated
  // AppColors.mintGreen/warmYellow as separate literals — now reference
  // the shared tokens directly instead.
  static const _moodData = [
    {'key': 'sad', 'emoji': '😢', 'label': 'Sad', 'color': Color(0xFF5B8DEF)},
    {
      'key': 'calm',
      'emoji': '😐',
      'label': 'Calm',
      'color': AppColors.mintGreen,
    },
    {
      'key': 'happy',
      'emoji': '🙂',
      'label': 'Happy',
      'color': AppColors.warmYellow,
    },
    {
      'key': 'excited',
      'emoji': '😄',
      'label': 'Excited',
      'color': Color(0xFFFF9F43),
    },
  ];

  static const _activityOptions = [
    'Ball Play',
    'Sound Imitation',
    'Mirror Imitation',
    'Object Matching',
    'Puzzle Activity',
    'Pretend Play',
    'Drawing / Art',
    'Gross Motor',
    'Fine Motor',
    'Sorting / Stacking',
    'Music / Rhythm',
    'Social Story',
    'Turn Taking',
    'Flash Cards',
    'Sensory Play',
    'Breathing Exercise',
    'Role Play',
    'AAC Device',
  ];

  @override
  void dispose() {
    _timer?.cancel();
    _privateCtr.dispose();
    _observationsCtr.dispose();
    _progressCtr.dispose();
    _behaviorCtr.dispose();
    _resolutionCtr.dispose();
    _whatWorkedCtr.dispose();
    _whatDidntCtr.dispose();
    _homeworkCtr.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (ref.read(sessionNotesProvider).loading) return;
    if (_submitting) return;
    setState(() => _submitting = true);
    _timer?.cancel();
    await _draftTail;
    if (!mounted) return;
    final payload = {
      ..._payload(),
      'expected_draft_version': _draftVersion ?? 'none',
      if (_sessionEditVersion != null)
        'expected_edit_version': _sessionEditVersion,
    };
    if (_activities.isEmpty &&
        [
          _attentionScore,
          _communicationScore,
          _motorScore,
          _behaviorScore,
        ].every((s) => s == null) &&
        [
          _whatWorkedCtr,
          _whatDidntCtr,
          _homeworkCtr,
          _privateCtr,
          _observationsCtr,
          _progressCtr,
        ].every((c) => c.text.trim().isEmpty)) {
      setState(() {
        _submitting = false;
        _draftMessage =
            'Record an observation or mark an assessed score before saving.';
      });
      return;
    }
    if (widget.isEditing) {
      await ref
          .read(sessionNotesProvider.notifier)
          .update(widget.session.id, payload);
    } else {
      await ref
          .read(sessionNotesProvider.notifier)
          .submit(widget.session.id, payload);
    }

    if (mounted && ref.read(sessionNotesProvider).success) {
      setState(() {
        _dirty = false;
        _submitting = false;
      });
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final warning = ref.read(sessionNotesProvider).recurrenceWarning;
      if (warning != null) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: const Text('Notes saved — booking needs attention'),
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
      Navigator.pop(context, true);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Session notes saved'),
          backgroundColor: AppColors.mintGreen,
        ),
      );
    } else if (mounted) {
      setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authProvider, (previous, next) {
      final old = previous?.valueOrNull?.user?.id;
      final current = next.valueOrNull?.user?.id;
      if (old != null && old != current) {
        _timer?.cancel();
        setState(() {
          _restoring = true;
          _dirty = false;
          _submitting = false;
          for (final c in [
            _whatWorkedCtr,
            _whatDidntCtr,
            _homeworkCtr,
            _privateCtr,
            _observationsCtr,
            _progressCtr,
            _behaviorCtr,
            _resolutionCtr,
          ]) {
            c.clear();
          }
        });
        Future.microtask(() {
          if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        });
      }
    });
    final state = ref.watch(sessionNotesProvider);

    return PopScope(
      canPop: !_dirty && !state.loading && !_submitting,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _leave();
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final r = Responsive(context);

          return Scaffold(
            backgroundColor: AppColors.background,
            appBar: AppBar(
              title: Text(
                widget.isEditing ? "Edit Session Notes" : "Session Notes",
              ),
              backgroundColor: AppColors.surface,
              elevation: 0,
            ),
            body: _restoring
                ? const Center(child: CircularProgressIndicator())
                : AbsorbPointer(
                    absorbing: _submitting,
                    child: Column(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            padding: EdgeInsets.all(r.w(20)),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: r.isDesktop ? 900 : double.infinity,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SessionNotesHeader(
                                    childName: widget.childName,
                                    session: widget.session,
                                  ),
                                  const SizedBox(height: 20),
                                  SectionTitle(
                                    title: "Child's Mood Today",
                                    icon: Icons.emoji_emotions_outlined,
                                  ),

                                  r.gapH(16),

                                  MoodSelector(
                                    selectedMood: _mood,
                                    moodData: _moodData,
                                    onChanged: (value) {
                                      _edit(() {
                                        _mood = value;
                                      });
                                    },
                                  ),

                                  r.gapH(28),

                                  SkillScoresSection(
                                    attentionScore: _attentionScore,
                                    communicationScore: _communicationScore,
                                    motorScore: _motorScore,
                                    behaviorScore: _behaviorScore,
                                    onAttentionChanged: (v) =>
                                        _edit(() => _attentionScore = v),
                                    onCommunicationChanged: (v) =>
                                        _edit(() => _communicationScore = v),
                                    onMotorChanged: (v) =>
                                        _edit(() => _motorScore = v),
                                    onBehaviorChanged: (v) =>
                                        _edit(() => _behaviorScore = v),
                                  ),

                                  r.gapH(28),

                                  SessionActivitiesSelector(
                                    activities: _activityOptions,
                                    selectedActivities: _activities,
                                    onChanged: (activities) {
                                      _edit(() {
                                        _activities = activities;
                                      });
                                    },
                                  ),

                                  r.gapH(28),

                                  const Text(
                                    'Scores remain unassessed until you select them. Leave a domain unassessed if it was not observed.',
                                  ),
                                  TextButton(
                                    onPressed: () => _edit(() {
                                      _attentionScore = null;
                                      _communicationScore = null;
                                      _motorScore = null;
                                      _behaviorScore = null;
                                    }),
                                    child: const Text('Clear assessed scores'),
                                  ),
                                  SessionObservationsSection(
                                    whatWorkedController: _whatWorkedCtr,
                                    whatDidntController: _whatDidntCtr,
                                    homeworkController: _homeworkCtr,
                                  ),

                                  TextField(
                                    controller: _privateCtr,
                                    maxLines: 3,
                                    maxLength: 10000,
                                    decoration: const InputDecoration(
                                      labelText:
                                          'Private clinician observations',
                                    ),
                                  ),
                                  TextField(
                                    controller: _observationsCtr,
                                    maxLines: 3,
                                    maxLength: 10000,
                                    decoration: const InputDecoration(
                                      labelText:
                                          'Private clinical observations',
                                    ),
                                  ),
                                  TextField(
                                    controller: _progressCtr,
                                    maxLines: 3,
                                    maxLength: 10000,
                                    decoration: const InputDecoration(
                                      labelText: 'Private progress log',
                                    ),
                                  ),
                                  TextField(
                                    controller: _behaviorCtr,
                                    maxLines: 2,
                                    maxLength: 10000,
                                    decoration: const InputDecoration(
                                      labelText:
                                          'Private behavior observations',
                                    ),
                                  ),
                                  TextField(
                                    controller: _resolutionCtr,
                                    maxLines: 2,
                                    maxLength: 10000,
                                    decoration: const InputDecoration(
                                      labelText: 'Private resolution notes',
                                    ),
                                  ),
                                  SwitchListTile(
                                    title: const Text('Follow-up required'),
                                    value: _followUp,
                                    onChanged: (v) =>
                                        _edit(() => _followUp = v),
                                  ),
                                  SwitchListTile(
                                    title: const Text(
                                      'Publish guidance and scores to parent',
                                    ),
                                    subtitle: const Text(
                                      'Private observations and progress logs stay within the clinical team.',
                                    ),
                                    value: _publish,
                                    onChanged: (v) => _edit(() => _publish = v),
                                  ),
                                  if (_draftMessage != null)
                                    Text(_draftMessage!),
                                  TextButton(
                                    onPressed: _saveDraft,
                                    child: const Text('Save private draft'),
                                  ),
                                  r.gapH(28),
                                ],
                              ),
                            ),
                          ),
                        ),

                        if (state.error != null)
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: r.w(20),
                              vertical: r.h(4),
                            ),
                            child: Text(
                              state.error!,
                              style: TextStyle(
                                color: AppColors.softCoral,
                                fontSize: r.sp(13),
                              ),
                            ),
                          ),

                        Container(
                          color: AppColors.surface,
                          padding: EdgeInsets.fromLTRB(
                            r.w(20),
                            r.h(12),
                            r.w(20),
                            r.h(28),
                          ),
                          child: SizedBox(
                            width: r.isDesktop ? 300 : double.infinity,
                            child: AppButton(
                              label: widget.isEditing
                                  ? "Update Notes"
                                  : "Save Notes",
                              loading: state.loading,
                              onPressed: _submit,
                              icon: Icons.check_circle_outline,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          );
        },
      ),
    );
  }
}
