import '../../core/utils/appointment_time.dart';
import 'recurrence_outcome.dart';
import 'dart:convert';

class SessionNotes {
  final String mood;
  final int? attentionScore;
  final int? communicationScore;
  final int? motorScore;
  final int? behaviorScore;
  final List<String> activities;
  final String? whatWorked;
  final String? whatDidntWork;
  final String? homework;
  final String? observations;
  final String? progressLog;
  final String? tantrums;
  final String? resolutionNotes;
  final bool followUpRequired;
  final bool syntheticGenerated;

  /// General free-text notes the therapist typed for this session — maps
  /// to the backend's `notes.notes` field (distinct from [observations]).
  /// Named `summary` here to avoid confusion with [SessionModel.notes]
  /// (the object this class itself represents).
  bool get hasMeasuredScores => [
    attentionScore,
    communicationScore,
    motorScore,
    behaviorScore,
  ].any((s) => s != null);
  double? get averageScore {
    final values = [
      attentionScore,
      communicationScore,
      motorScore,
      behaviorScore,
    ].whereType<int>().toList();
    return values.isEmpty
        ? null
        : values.reduce((a, b) => a + b) / values.length;
  }

  final String? summary;

  /// When the therapist submitted these session notes.
  final DateTime? submittedAt;

  const SessionNotes({
    required this.mood,
    required this.attentionScore,
    required this.communicationScore,
    required this.motorScore,
    required this.behaviorScore,
    required this.activities,
    this.whatWorked,
    this.whatDidntWork,
    this.homework,
    this.observations,
    this.progressLog,
    this.tantrums,
    this.resolutionNotes,
    this.followUpRequired = false,
    this.syntheticGenerated = false,
    this.summary,
    this.submittedAt,
  });

  @override
  String toString() {
    return const JsonEncoder.withIndent('  ').convert(toJson());
  }

  factory SessionNotes.fromJson(Map<String, dynamic> j) => SessionNotes(
    mood: j['mood'] as String? ?? 'Not recorded',
    attentionScore: j['attention_score'] as int?,
    communicationScore: j['communication_score'] as int?,
    motorScore: j['motor_score'] as int?,
    behaviorScore: j['behavior_score'] as int?,
    activities:
        (j['activities'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [],
    whatWorked: j['what_worked'] as String?,
    whatDidntWork: j['what_didnt_work'] as String?,
    homework: j['homework'] as String?,
    observations: j['observations'] as String?,
    progressLog: j['progress_log'] as String?,
    tantrums: j['tantrums_observed'] as String?,
    resolutionNotes: j['resolution_notes'] as String?,
    followUpRequired: j['follow_up_required'] as bool? ?? false,
    syntheticGenerated: j['synthetic_generated'] == true,
    summary: j['notes'] as String?,
    submittedAt: j['submitted_at'] != null
        ? DateTime.tryParse(j['submitted_at'] as String)?.toLocal()
        : null,
  );

  Map<String, dynamic> toJson() {
    return {
      'mood': mood,
      'attention_score': attentionScore,
      'communication_score': communicationScore,
      'motor_score': motorScore,
      'behavior_score': behaviorScore,
      'activities': activities,
      'what_worked': whatWorked,
      'what_didnt_work': whatDidntWork,
      'homework': homework,
      'observations': observations,
      'progress_log': progressLog,
      'tantrums_observed': tantrums,
      'resolution_notes': resolutionNotes,
      'follow_up_required': followUpRequired,
      'notes': summary,
      'submitted_at': submittedAt?.toIso8601String(),
    };
  }
}

class SessionModel {
  final String? centerTimezone;
  final DateTime? centerScheduledAt;
  final DateTime? centerEndAt;
  final String? offlineLocation;

  /// Opaque server concurrency token. Never parse/reformat before sending.
  final String? editVersion;
  final RecurrenceOutcome? recurrence;
  final String id;
  final String childId;
  final String therapistId;
  final DateTime scheduledAt;
  final DateTime endAt;
  final int durationMin;
  final String type; // speech | ot | behavior | special_ed
  final String mode; // online | offline
  final String status; // scheduled | completed | cancelled

  /// Whether attendance is pending
  final bool hasPendingAttendance;

  /// Present only for online sessions
  final String? meetingLink;
  final String calendarSyncStatus;

  final SessionNotes? notes;
  final bool notesPublished;

  const SessionModel({
    this.centerTimezone,
    this.centerScheduledAt,
    this.centerEndAt,
    this.offlineLocation,
    this.editVersion,
    this.recurrence,
    required this.id,
    required this.childId,
    required this.therapistId,
    required this.scheduledAt,
    required this.endAt,
    required this.durationMin,
    required this.type,
    required this.mode,
    required this.status,
    required this.hasPendingAttendance,
    this.meetingLink,
    this.calendarSyncStatus = 'disabled',
    this.notes,
    this.notesPublished = true,
  });

  factory SessionModel.fromJson(Map<String, dynamic> j) {
    final scheduledAtStr = j['scheduled_at'] as String?;
    final endAtStr = j['end_at'] as String?;
    final notesJson = j['notes'] as Map<String, dynamic>?;

    final rawMeetingLink = (j['meeting_link'] ?? j['meetingLink'])
        ?.toString()
        .trim();

    final scheduledAt = scheduledAtStr != null
        ? DateTime.parse(scheduledAtStr).toLocal()
        : DateTime.now();

    final duration = j['duration_min'] as int? ?? 45;

    final endAt = endAtStr != null
        ? DateTime.parse(endAtStr).toLocal()
        : scheduledAt.add(Duration(minutes: duration));

    return SessionModel(
      centerTimezone: j['center_timezone'] as String?,
      centerScheduledAt: j['center_scheduled_at'] == null
          ? null
          : appointmentWallTime(j['center_scheduled_at'] as String),
      centerEndAt: j['center_end_at'] == null
          ? null
          : appointmentWallTime(j['center_end_at'] as String),
      offlineLocation: j['offline_location'] as String?,
      editVersion: j['updated_at'] as String?,
      recurrence: RecurrenceOutcome.fromJson(j['recurrence']),
      id: j['_id']?.toString() ?? '',
      childId: j['child_id']?.toString() ?? '',
      therapistId: j['therapist_id']?.toString() ?? '',
      scheduledAt: scheduledAt,
      endAt: endAt,
      durationMin: duration,
      type: j['type'] as String? ?? 'speech',
      mode: j['mode'] as String? ?? 'offline',
      status: j['status'] as String? ?? 'scheduled',
      hasPendingAttendance: j['hasPendingAttendance'] as bool? ?? false,
      calendarSyncStatus: j['calendar_sync_status'] as String? ?? 'disabled',
      meetingLink: (rawMeetingLink == null || rawMeetingLink.isEmpty)
          ? null
          : rawMeetingLink,
      notesPublished: j['notes_published'] != false,
      notes: notesJson != null ? SessionNotes.fromJson(notesJson) : null,
    );
  }

  String? get calendarSyncMessage => mode != 'online' || status == 'cancelled'
      ? null
      : switch (calendarSyncStatus) {
          'pending' => 'Meeting link is being prepared. Refresh shortly.',
          'failed' =>
            'Appointment saved. Meeting setup needs attention from your centre.',
          'not_connected' =>
            'Appointment saved. Your centre must connect Google Calendar to prepare Meet.',
          'action_required' =>
            'Appointment saved. Ask your centre to review Calendar setup.',
          'connection_changed' =>
            'Appointment saved. The centre must review its Google account connection.',
          'drifted' =>
            'Appointment saved. The centre is reviewing a change in Google Calendar.',
          'cleanup_required' =>
            'Google Calendar cleanup needs attention from your centre.',
          _ => null,
        };

  /// Match the server check-in window, including sessions with submitted notes.
  bool get canMarkAttendanceNow {
    final now = DateTime.now();
    return hasPendingAttendance &&
        const ['scheduled', 'completed'].contains(status) &&
        !now.isBefore(scheduledAt.subtract(const Duration(minutes: 30))) &&
        !now.isAfter(endAt.add(const Duration(hours: 2)));
  }

  String get typeLabel => labelForType(type);

  static String labelForType(String type) => switch (type) {
    'speech' => 'Speech Therapy',
    'ot' => 'Occupational Therapy',
    'behavior' => 'Behavioral Therapy',
    'special_ed' => 'Special Education',
    'sensory_integration' => 'Sensory Integration',
    'physical' => 'Physical Therapy',
    'social_skills' => 'Social Skills',
    'aba' => 'Applied Behavior Analysis',
    _ => type,
  };
}
