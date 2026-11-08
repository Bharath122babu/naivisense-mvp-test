class HomePlanModel {
  final String? editVersion;
  final bool? serverCurrent;
  bool get isCurrent {
    final day = centerNow;
    final offset = Duration(
      seconds:
          centerUtcOffsetSeconds ?? DateTime.now().timeZoneOffset.inSeconds,
    );
    final start = startDate.toUtc().add(offset);
    final end = endDate.toUtc().add(offset);
    final date = DateTime.utc(day.year, day.month, day.day);
    return isActive &&
        !date.isBefore(DateTime.utc(start.year, start.month, start.day)) &&
        !date.isAfter(DateTime.utc(end.year, end.month, end.day));
  }

  final int? centerUtcOffsetSeconds;
  DateTime get centerNow => centerUtcOffsetSeconds == null
      ? DateTime.now()
      : DateTime.now().toUtc().add(Duration(seconds: centerUtcOffsetSeconds!));
  final String id;
  final String childId;
  final String therapistId;
  final String title;
  final String description;
  final List<HomePlanGuideline> generalGuidelines;
  final List<String> dos;
  final List<String> donts;
  final CaregiverInstructions? caregiverInstructions;
  final List<String> safety;
  final String notes;
  final DateTime startDate;
  final DateTime endDate;
  final List<HomePlanTask> tasks;
  final Map<String, dynamic>? aiDraftDiff;
  final bool isActive;

  /// The AiDraft this plan was approved from — absent on plans approved
  /// before this field existed. Lets an approved plan loaded fresh (no
  /// in-memory draft state, e.g. after navigating back or restarting the
  /// app) still be routed to the correct draft-update endpoint when
  /// edited, instead of only ever working within the same session that
  /// generated it.
  final String? draftId;

  const HomePlanModel({
    this.editVersion,
    this.serverCurrent,
    this.centerUtcOffsetSeconds,
    required this.id,
    required this.childId,
    required this.therapistId,
    required this.title,
    required this.description,
    required this.generalGuidelines,
    required this.dos,
    required this.donts,
    required this.caregiverInstructions,
    required this.safety,
    required this.notes,
    required this.startDate,
    required this.endDate,
    required this.tasks,
    required this.aiDraftDiff,
    required this.isActive,
    this.draftId,
  });

  factory HomePlanModel.fromJson(Map<String, dynamic> json) {
    return HomePlanModel(
      editVersion: json['updated_at']?.toString(),
      serverCurrent: json['is_current'] as bool?,
      centerUtcOffsetSeconds: (json['center_utc_offset_seconds'] as num?)
          ?.toInt(),
      id: _string(json['_id']),
      childId: _string(json['child_id']),
      therapistId: _string(json['therapist_id']),
      title: _string(json['title']),
      description: _string(json['description']),
      generalGuidelines: _list(json['general_guidelines'])
          .map(
            (item) => HomePlanGuideline.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
      dos: _stringList(json['dos']),
      donts: _stringList(json['donts']),
      caregiverInstructions:
          json['caregiver_instructions'] is Map<String, dynamic>
          ? CaregiverInstructions.fromJson(
              Map<String, dynamic>.from(json['caregiver_instructions'] as Map),
            )
          : json['caregiver_instructions'] is Map
          ? CaregiverInstructions.fromJson(
              Map<String, dynamic>.from(json['caregiver_instructions'] as Map),
            )
          : null,
      safety: _stringList(json['safety']),
      notes: _string(json['notes']),
      startDate: _date(json['start_date']),
      endDate: _date(json['end_date']),
      tasks: _list(json['tasks'])
          .map(
            (task) =>
                HomePlanTask.fromJson(Map<String, dynamic>.from(task as Map)),
          )
          .toList(),
      aiDraftDiff: json['ai_draft_diff'] is Map
          ? Map<String, dynamic>.from(json['ai_draft_diff'] as Map)
          : null,
      isActive: json['is_active'] as bool? ?? true,
      draftId: json['draft_id'] == null ? null : _string(json['draft_id']),
    );
  }

  static String _string(dynamic value) {
    if (value == null) return '';

    if (value is Map) {
      return value['_id']?.toString() ?? '';
    }

    return value.toString();
  }

  static List<dynamic> _list(dynamic value) {
    if (value is List) {
      return value;
    }

    return [];
  }

  static List<String> _stringList(dynamic value) {
    if (value is! List) {
      return [];
    }

    return value.map((e) => e.toString()).toList();
  }

  static DateTime _date(dynamic value) {
    if (value is DateTime) {
      return value;
    }

    if (value is String) {
      return DateTime.tryParse(value) ?? DateTime.now();
    }

    return DateTime.now();
  }

  List<HomePlanTask> get morningTasks {
    return tasks.where((task) => task.timeOfDay == 'morning').toList();
  }

  List<HomePlanTask> get afternoonTasks {
    return tasks.where((task) => task.timeOfDay == 'afternoon').toList();
  }

  List<HomePlanTask> get eveningTasks {
    return tasks.where((task) => task.timeOfDay == 'evening').toList();
  }

  HomePlanModel copyWith({
    String? id,
    String? childId,
    String? therapistId,
    String? title,
    String? description,
    List<HomePlanGuideline>? generalGuidelines,
    List<String>? dos,
    List<String>? donts,
    CaregiverInstructions? caregiverInstructions,
    List<String>? safety,
    String? notes,
    DateTime? startDate,
    DateTime? endDate,
    List<HomePlanTask>? tasks,
    Map<String, dynamic>? aiDraftDiff,
    bool? isActive,
    String? draftId,
  }) {
    return HomePlanModel(
      editVersion: editVersion,
      serverCurrent: serverCurrent,
      id: id ?? this.id,
      centerUtcOffsetSeconds: centerUtcOffsetSeconds,
      childId: childId ?? this.childId,
      therapistId: therapistId ?? this.therapistId,
      title: title ?? this.title,
      description: description ?? this.description,
      generalGuidelines: generalGuidelines ?? this.generalGuidelines,
      dos: dos ?? this.dos,
      donts: donts ?? this.donts,
      caregiverInstructions:
          caregiverInstructions ?? this.caregiverInstructions,
      safety: safety ?? this.safety,
      notes: notes ?? this.notes,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      tasks: tasks ?? this.tasks,
      aiDraftDiff: aiDraftDiff ?? this.aiDraftDiff,
      isActive: isActive ?? this.isActive,
      draftId: draftId ?? this.draftId,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      if (editVersion != null) 'expected_edit_version': editVersion,
      'child_id': childId,
      'therapist_id': therapistId,
      'title': title,
      'description': description,
      'general_guidelines': generalGuidelines.map((e) => e.toJson()).toList(),
      'dos': dos,
      'donts': donts,
      'caregiver_instructions': caregiverInstructions?.toJson(),
      'safety': safety,
      'notes': notes,
      'start_date': startDate.toIso8601String(),
      'end_date': endDate.toIso8601String(),
      'tasks': tasks.map((e) => e.toJson()).toList(),
      'ai_draft_diff': aiDraftDiff,
      'is_active': isActive,
      'draft_id': draftId,
    };
  }

  Map<String, dynamic> toDraftJson() {
    return {
      'title': title,
      'description': description,
      'general_guidelines': generalGuidelines.map((e) => e.toJson()).toList(),
      'tasks': tasks.map((task) => task.toDraftJson()).toList(),
      'dos': dos,
      'donts': donts,
      'caregiver_instructions': caregiverInstructions?.toJson(),
      'safety': safety,
      'notes': notes,
    };
  }
}

class HomePlanGuideline {
  final String category;
  final String title;
  final String description;

  const HomePlanGuideline({
    required this.category,
    required this.title,
    required this.description,
  });

  factory HomePlanGuideline.fromJson(Map<String, dynamic> json) {
    return HomePlanGuideline(
      category: json['category']?.toString() ?? 'general',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {'category': category, 'title': title, 'description': description};
  }

  HomePlanGuideline copyWith({
    String? category,
    String? title,
    String? description,
  }) {
    return HomePlanGuideline(
      category: category ?? this.category,
      title: title ?? this.title,
      description: description ?? this.description,
    );
  }
}

class CaregiverInstructions {
  final List<String> communication;
  final List<String> rewardSystem;
  final List<String> routineSupport;
  final List<String> observationPoints;

  const CaregiverInstructions({
    required this.communication,
    required this.rewardSystem,
    required this.routineSupport,
    required this.observationPoints,
  });

  factory CaregiverInstructions.fromJson(Map<String, dynamic> json) {
    return CaregiverInstructions(
      communication: _stringList(json['communication']),
      rewardSystem: _stringList(json['reward_system']),
      routineSupport: _stringList(json['routine_support']),
      observationPoints: _stringList(json['observation_points']),
    );
  }

  static List<String> _stringList(dynamic value) {
    if (value is! List) {
      return [];
    }

    return value.map((e) => e.toString()).toList();
  }

  Map<String, dynamic> toJson() {
    return {
      'communication': communication,
      'reward_system': rewardSystem,
      'routine_support': routineSupport,
      'observation_points': observationPoints,
    };
  }

  CaregiverInstructions copyWith({
    List<String>? communication,
    List<String>? rewardSystem,
    List<String>? routineSupport,
    List<String>? observationPoints,
  }) {
    return CaregiverInstructions(
      communication: communication ?? this.communication,
      rewardSystem: rewardSystem ?? this.rewardSystem,
      routineSupport: routineSupport ?? this.routineSupport,
      observationPoints: observationPoints ?? this.observationPoints,
    );
  }
}

class HomePlanTask {
  final String taskId;
  final String title;
  final String description;
  final String icon;
  final String timeOfDay;
  final String? scheduledTime;
  final int durationMin;
  final String frequency;
  final List<String> daysOfWeek;
  final List<String> goals;
  final List<String> benefits;
  final List<String> materials;
  final List<String> instructions;
  final int targetCount;
  final String notes;

  const HomePlanTask({
    required this.taskId,
    required this.title,
    required this.description,
    required this.icon,
    required this.timeOfDay,
    required this.scheduledTime,
    required this.durationMin,
    required this.frequency,
    required this.daysOfWeek,
    required this.goals,
    required this.benefits,
    required this.materials,
    required this.instructions,
    required this.targetCount,
    required this.notes,
  });

  factory HomePlanTask.fromJson(Map<String, dynamic> json) {
    return HomePlanTask(
      taskId: json['task_id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      icon: json['icon']?.toString() ?? '✅',
      timeOfDay: json['time_of_day']?.toString() ?? 'morning',
      scheduledTime: json['scheduled_time']?.toString(),
      durationMin: (json['duration_min'] as num?)?.toInt() ?? 15,
      frequency: json['frequency']?.toString() ?? 'daily',
      daysOfWeek: _stringList(json['days_of_week']),
      goals: _stringList(json['goals']),
      benefits: _stringList(json['benefits']),
      materials: _stringList(json['materials']),
      instructions: _stringList(json['instructions']),
      targetCount: (json['target_count'] as num?)?.toInt() ?? 1,
      notes: json['notes']?.toString() ?? '',
    );
  }

  static List<String> _stringList(dynamic value) {
    if (value is! List) {
      return [];
    }

    return value.map((e) => e.toString()).toList();
  }

  Map<String, dynamic> toJson() {
    return {
      'task_id': taskId,
      'title': title,
      'description': description,
      'icon': icon,
      'time_of_day': timeOfDay,
      'scheduled_time': scheduledTime,
      'duration_min': durationMin,
      'frequency': frequency,
      'days_of_week': daysOfWeek,
      'goals': goals,
      'benefits': benefits,
      'materials': materials,
      'instructions': instructions,
      'target_count': targetCount,
      'notes': notes,
    };
  }

  Map<String, dynamic> toDraftJson() {
    return {
      'task_id': taskId,
      'title': title,
      'description': description,
      'scheduled_time': scheduledTime,
      'duration_min': durationMin,
      'frequency': frequency,
      'days_of_week': daysOfWeek,
      'goals': goals,
      'benefits': benefits,
      'materials': materials,
      'instructions': instructions,
      'target_count': targetCount,
      'notes': notes,
    };
  }

  HomePlanTask copyWith({
    String? taskId,
    String? title,
    String? description,
    String? icon,
    String? timeOfDay,
    String? scheduledTime,
    int? durationMin,
    String? frequency,
    List<String>? daysOfWeek,
    List<String>? goals,
    List<String>? benefits,
    List<String>? materials,
    List<String>? instructions,
    int? targetCount,
    String? notes,
  }) {
    return HomePlanTask(
      taskId: taskId ?? this.taskId,
      title: title ?? this.title,
      description: description ?? this.description,
      icon: icon ?? this.icon,
      timeOfDay: timeOfDay ?? this.timeOfDay,
      scheduledTime: scheduledTime ?? this.scheduledTime,
      durationMin: durationMin ?? this.durationMin,
      frequency: frequency ?? this.frequency,
      daysOfWeek: daysOfWeek ?? this.daysOfWeek,
      goals: goals ?? this.goals,
      benefits: benefits ?? this.benefits,
      materials: materials ?? this.materials,
      instructions: instructions ?? this.instructions,
      targetCount: targetCount ?? this.targetCount,
      notes: notes ?? this.notes,
    );
  }
}
