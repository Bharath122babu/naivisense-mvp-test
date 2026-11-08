import 'home_plan.dart';

class EditableHomePlanModel {
  String id;
  String? editVersion;
  String title;
  String description;
  List<EditableHomeGuideline> generalGuidelines;
  List<EditableHomeTask> tasks;
  List<String> dos;
  List<String> donts;
  EditableCaregiverInstructions? caregiverInstructions;
  List<String> safety;
  String notes;

  EditableHomePlanModel({
    this.id = '',
    this.editVersion,
    this.title = '',
    this.description = '',
    List<EditableHomeGuideline>? generalGuidelines,
    List<EditableHomeTask>? tasks,
    List<String>? dos,
    List<String>? donts,
    this.caregiverInstructions,
    List<String>? safety,
    this.notes = '',
  }) : generalGuidelines = generalGuidelines ?? [],
       tasks = tasks ?? [],
       dos = dos ?? [],
       donts = donts ?? [],
       safety = safety ?? [];

  factory EditableHomePlanModel.fromJson(Map<String, dynamic> json) {
    return EditableHomePlanModel(
      id: json['_id']?.toString() ?? '',
      editVersion: json['updated_at']?.toString(),
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      generalGuidelines:
          (json['general_guidelines'] as List<dynamic>?)
              ?.map(
                (item) => EditableHomeGuideline.fromJson(
                  Map<String, dynamic>.from(item as Map),
                ),
              )
              .toList() ??
          [],
      tasks:
          (json['tasks'] as List<dynamic>?)
              ?.map(
                (item) => EditableHomeTask.fromJson(
                  Map<String, dynamic>.from(item as Map),
                ),
              )
              .toList() ??
          [],
      dos: _stringList(json['dos']),
      donts: _stringList(json['donts']),
      caregiverInstructions: json['caregiver_instructions'] is Map
          ? EditableCaregiverInstructions.fromJson(
              Map<String, dynamic>.from(json['caregiver_instructions'] as Map),
            )
          : null,
      safety: _stringList(json['safety']),
      notes: json['notes'] as String? ?? '',
    );
  }

  factory EditableHomePlanModel.fromModel(HomePlanModel model) {
    return EditableHomePlanModel(
      id: model.id,
      editVersion: model.editVersion,
      title: model.title,
      description: model.description,
      generalGuidelines: model.generalGuidelines
          .map(
            (guideline) => EditableHomeGuideline(
              category: guideline.category,
              title: guideline.title,
              description: guideline.description,
            ),
          )
          .toList(),
      tasks: model.tasks
          .map(
            (task) => EditableHomeTask(
              taskId: task.taskId,
              title: task.title,
              description: task.description,
              icon: task.icon,
              scheduledTime: task.scheduledTime,
              timeOfDay: task.timeOfDay,
              durationMin: task.durationMin,
              frequency: task.frequency,
              daysOfWeek: List<String>.from(task.daysOfWeek),
              goals: List<String>.from(task.goals),
              benefits: List<String>.from(task.benefits),
              materials: List<String>.from(task.materials),
              instructions: List<String>.from(task.instructions),
              targetCount: task.targetCount,
              notes: task.notes,
            ),
          )
          .toList(),
      dos: List<String>.from(model.dos),
      donts: List<String>.from(model.donts),
      safety: List<String>.from(model.safety),
      caregiverInstructions: model.caregiverInstructions != null
          ? EditableCaregiverInstructions.fromModel(
              model.caregiverInstructions!,
            )
          : null,
      notes: model.notes,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (editVersion != null) 'expected_edit_version': editVersion,
      'title': title,
      'description': description,
      'general_guidelines': generalGuidelines
          .map((item) => item.toJson())
          .toList(),
      'tasks': tasks.map((task) => task.toJson()).toList(),
      'dos': List<String>.from(dos),
      'donts': List<String>.from(donts),
      if (caregiverInstructions != null)
        'caregiver_instructions': caregiverInstructions!.toJson(),
      'safety': List<String>.from(safety),
      'notes': notes,
    };
  }

  HomePlanModel toModel({
    String id = '',
    String childId = '',
    String therapistId = '',
    DateTime? startDate,
    DateTime? endDate,
    bool isActive = true,
  }) {
    return HomePlanModel(
      editVersion: editVersion,
      id: id.isEmpty ? this.id : id,
      childId: childId,
      therapistId: therapistId,
      title: title,
      description: description,
      generalGuidelines: generalGuidelines
          .map(
            (guideline) => HomePlanGuideline(
              category: guideline.category,
              title: guideline.title,
              description: guideline.description,
            ),
          )
          .toList(),
      dos: List<String>.from(dos),
      donts: List<String>.from(donts),
      caregiverInstructions: caregiverInstructions != null
          ? CaregiverInstructions(
              communication: List<String>.from(
                caregiverInstructions!.communication,
              ),
              rewardSystem: List<String>.from(
                caregiverInstructions!.rewardSystem,
              ),
              routineSupport: List<String>.from(
                caregiverInstructions!.routineSupport,
              ),
              observationPoints: List<String>.from(
                caregiverInstructions!.observationPoints,
              ),
            )
          : null,
      safety: List<String>.from(safety),
      notes: notes,
      startDate: startDate ?? DateTime.now(),
      endDate: endDate ?? DateTime.now(),
      tasks: tasks.map((task) => task.toHomePlanTask()).toList(),
      aiDraftDiff: {},
      isActive: isActive,
    );
  }

  EditableHomePlanModel copyWith({
    String? title,
    String? description,
    List<EditableHomeGuideline>? generalGuidelines,
    List<EditableHomeTask>? tasks,
    List<String>? dos,
    List<String>? donts,
    EditableCaregiverInstructions? caregiverInstructions,
    List<String>? safety,
    String? notes,
  }) {
    return EditableHomePlanModel(
      id: id,
      editVersion: editVersion,
      title: title ?? this.title,
      description: description ?? this.description,
      generalGuidelines: generalGuidelines ?? this.generalGuidelines,
      tasks: tasks ?? this.tasks,
      dos: dos ?? this.dos,
      donts: donts ?? this.donts,
      caregiverInstructions:
          caregiverInstructions ?? this.caregiverInstructions,
      safety: safety ?? this.safety,
      notes: notes ?? this.notes,
    );
  }

  static List<String> _stringList(dynamic value) {
    if (value is! List) return [];

    return value.map((item) => item.toString()).toList();
  }
}

class EditableHomeGuideline {
  String category;
  String title;
  String description;

  EditableHomeGuideline({
    this.category = 'general',
    this.title = '',
    this.description = '',
  });

  factory EditableHomeGuideline.fromJson(Map<String, dynamic> json) {
    return EditableHomeGuideline(
      category: json['category'] as String? ?? 'general',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {'category': category, 'title': title, 'description': description};
  }

  EditableHomeGuideline copyWith({
    String? category,
    String? title,
    String? description,
  }) {
    return EditableHomeGuideline(
      category: category ?? this.category,
      title: title ?? this.title,
      description: description ?? this.description,
    );
  }
}

class EditableHomeTask {
  String taskId;
  String title;
  String description;
  String icon;
  String? scheduledTime;
  String timeOfDay;
  int durationMin;
  String frequency;
  List<String> daysOfWeek;
  List<String> goals;
  List<String> benefits;
  List<String> materials;
  List<String> instructions;
  int targetCount;
  String notes;

  EditableHomeTask({
    this.taskId = '',
    this.title = '',
    this.description = '',
    this.icon = '✅',
    this.scheduledTime,
    this.timeOfDay = 'morning',
    this.durationMin = 15,
    this.frequency = 'daily',
    List<String>? daysOfWeek,
    List<String>? goals,
    List<String>? benefits,
    List<String>? materials,
    List<String>? instructions,
    this.targetCount = 1,
    this.notes = '',
  }) : daysOfWeek = daysOfWeek ?? [],
       goals = goals ?? [],
       benefits = benefits ?? [],
       materials = materials ?? [],
       instructions = instructions ?? [];

  factory EditableHomeTask.fromJson(Map<String, dynamic> json) {
    return EditableHomeTask(
      taskId: json['task_id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      icon: json['icon']?.toString() ?? '✅',
      timeOfDay: json['time_of_day']?.toString() ?? 'morning',
      scheduledTime: json['scheduled_time']?.toString(),
      durationMin: (json['duration_min'] as num?)?.toInt() ?? 15,
      frequency: json['frequency']?.toString() ?? 'daily',
      daysOfWeek:
          (json['days_of_week'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      goals:
          (json['goals'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      benefits:
          (json['benefits'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      materials:
          (json['materials'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      instructions:
          (json['instructions'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      targetCount: (json['target_count'] as num?)?.toInt() ?? 1,
      notes: json['notes']?.toString() ?? '',
    );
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
      'days_of_week': List<String>.from(daysOfWeek),
      'goals': List<String>.from(goals),
      'benefits': List<String>.from(benefits),
      'materials': List<String>.from(materials),
      'instructions': List<String>.from(instructions),
      'target_count': targetCount,
      'notes': notes,
    };
  }

  HomePlanTask toHomePlanTask() {
    return HomePlanTask(
      taskId: taskId,
      title: title,
      description: description,
      icon: icon,
      timeOfDay: timeOfDay,
      durationMin: durationMin,
      frequency: frequency,
      targetCount: targetCount,
      scheduledTime: scheduledTime,
      daysOfWeek: List<String>.from(daysOfWeek),
      goals: List<String>.from(goals),
      benefits: List<String>.from(benefits),
      materials: List<String>.from(materials),
      instructions: List<String>.from(instructions),
      notes: notes,
    );
  }

  EditableHomeTask copyWith({
    String? taskId,
    String? title,
    String? description,
    String? icon,
    String? scheduledTime,
    String? timeOfDay,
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
    return EditableHomeTask(
      taskId: taskId ?? this.taskId,
      title: title ?? this.title,
      description: description ?? this.description,
      icon: icon ?? this.icon,
      scheduledTime: scheduledTime ?? this.scheduledTime,
      timeOfDay: timeOfDay ?? this.timeOfDay,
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

class EditableCaregiverInstructions {
  List<String> communication;
  List<String> rewardSystem;
  List<String> routineSupport;
  List<String> observationPoints;

  EditableCaregiverInstructions({
    List<String>? communication,
    List<String>? rewardSystem,
    List<String>? routineSupport,
    List<String>? observationPoints,
  }) : communication = communication ?? [],
       rewardSystem = rewardSystem ?? [],
       routineSupport = routineSupport ?? [],
       observationPoints = observationPoints ?? [];

  factory EditableCaregiverInstructions.fromJson(Map<String, dynamic> json) {
    return EditableCaregiverInstructions(
      communication: _stringList(json['communication']),
      rewardSystem: _stringList(json['reward_system']),
      routineSupport: _stringList(json['routine_support']),
      observationPoints: _stringList(json['observation_points']),
    );
  }

  factory EditableCaregiverInstructions.fromModel(CaregiverInstructions model) {
    return EditableCaregiverInstructions(
      communication: List<String>.from(model.communication),
      rewardSystem: List<String>.from(model.rewardSystem),
      routineSupport: List<String>.from(model.routineSupport),
      observationPoints: List<String>.from(model.observationPoints),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'communication': List<String>.from(communication),
      'reward_system': List<String>.from(rewardSystem),
      'routine_support': List<String>.from(routineSupport),
      'observation_points': List<String>.from(observationPoints),
    };
  }

  EditableCaregiverInstructions copyWith({
    List<String>? communication,
    List<String>? rewardSystem,
    List<String>? routineSupport,
    List<String>? observationPoints,
  }) {
    return EditableCaregiverInstructions(
      communication: communication ?? this.communication,
      rewardSystem: rewardSystem ?? this.rewardSystem,
      routineSupport: routineSupport ?? this.routineSupport,
      observationPoints: observationPoints ?? this.observationPoints,
    );
  }

  static List<String> _stringList(dynamic value) {
    if (value is! List) return [];

    return value.map((item) => item.toString()).toList();
  }
}
