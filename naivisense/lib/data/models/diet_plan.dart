class DietPlanModel {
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
  final String draftId;
  final String therapistId;

  final DateTime startDate;
  final DateTime endDate;

  final bool isActive;

  final String title;
  final String? timezone;
  final String? description;

  final List<Meal> meals;

  final List<Guideline> generalGuidelines;
  final List<Guideline> dos;
  final List<Guideline> donts;

  final CaregiverInstructions? caregiverInstructions;

  final List<Guideline> safety;

  const DietPlanModel({
    this.editVersion,
    this.serverCurrent,
    this.centerUtcOffsetSeconds,
    required this.id,
    required this.childId,
    required this.draftId,
    required this.therapistId,
    required this.startDate,
    required this.endDate,
    required this.isActive,
    required this.title,
    this.timezone,
    this.description,
    required this.meals,
    required this.generalGuidelines,
    required this.dos,
    required this.donts,
    this.caregiverInstructions,
    required this.safety,
  });

  factory DietPlanModel.fromJson(Map<String, dynamic> json) {
    return DietPlanModel(
      editVersion: json['updated_at']?.toString(),
      serverCurrent: json['is_current'] as bool?,
      centerUtcOffsetSeconds: (json['center_utc_offset_seconds'] as num?)
          ?.toInt(),
      id: json['_id']?.toString() ?? '',

      childId: json['child_id']?.toString() ?? '',

      draftId: json['draft_id']?.toString() ?? '',

      therapistId: json['therapist_id']?.toString() ?? '',

      startDate:
          DateTime.tryParse(json['start_date']?.toString() ?? '') ??
          DateTime.now(),

      endDate:
          DateTime.tryParse(json['end_date']?.toString() ?? '') ??
          DateTime.now(),

      isActive: json['is_active'] ?? true,

      title: json['title']?.toString() ?? '',

      timezone: json['timezone']?.toString(),

      // Backend returns "notes" after approval
      description: json['description']?.toString() ?? json['notes']?.toString(),

      meals: (json['meals'] as List<dynamic>? ?? [])
          .map((e) => Meal.fromJson(e as Map<String, dynamic>))
          .toList(),

      generalGuidelines: (json['general_guidelines'] as List<dynamic>? ?? [])
          .map((e) => Guideline.fromJson(e))
          .toList(),

      dos: (json['dos'] as List<dynamic>? ?? [])
          .map((e) => Guideline.fromJson(e))
          .toList(),

      donts: (json['donts'] as List<dynamic>? ?? [])
          .map((e) => Guideline.fromJson(e))
          .toList(),

      caregiverInstructions: json['caregiver_instructions'] == null
          ? null
          : CaregiverInstructions.fromJson(
              json['caregiver_instructions'] as Map<String, dynamic>,
            ),

      safety: (json['safety'] as List<dynamic>? ?? [])
          .map((e) => Guideline.fromJson(e))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      if (editVersion != null) 'expected_edit_version': editVersion,

      'child_id': childId,

      'draft_id': draftId,

      'therapist_id': therapistId,

      'start_date': startDate.toIso8601String(),

      'end_date': endDate.toIso8601String(),

      'is_active': isActive,

      'title': title,

      'timezone': timezone,

      // support both names
      'description': description,
      'notes': description,

      'meals': meals.map((e) => e.toJson()).toList(),

      'general_guidelines': generalGuidelines.map((e) => e.toJson()).toList(),

      'dos': dos.map((e) => e.toJson()).toList(),

      'donts': donts.map((e) => e.toJson()).toList(),

      'caregiver_instructions': caregiverInstructions?.toJson(),

      'safety': safety.map((e) => e.toJson()).toList(),
    };
  }

  DietPlanModel copyWith({
    String? id,
    String? childId,
    String? draftId,
    String? therapistId,
    DateTime? startDate,
    DateTime? endDate,
    bool? isActive,
    String? title,
    String? timezone,
    String? description,
    List<Meal>? meals,
    List<Guideline>? generalGuidelines,
    List<Guideline>? dos,
    List<Guideline>? donts,
    CaregiverInstructions? caregiverInstructions,
    List<Guideline>? safety,
  }) {
    return DietPlanModel(
      editVersion: editVersion,
      serverCurrent: serverCurrent,
      id: id ?? this.id,
      centerUtcOffsetSeconds: centerUtcOffsetSeconds,
      childId: childId ?? this.childId,
      draftId: draftId ?? this.draftId,
      therapistId: therapistId ?? this.therapistId,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      isActive: isActive ?? this.isActive,
      title: title ?? this.title,
      timezone: timezone ?? this.timezone,
      description: description ?? this.description,
      meals: meals ?? this.meals,
      generalGuidelines: generalGuidelines ?? this.generalGuidelines,
      dos: dos ?? this.dos,
      donts: donts ?? this.donts,
      caregiverInstructions:
          caregiverInstructions ?? this.caregiverInstructions,
      safety: safety ?? this.safety,
    );
  }
}

class Meal {
  final String mealId;
  final String name;
  final String mealTime;
  final String scheduledTime;
  final String? description;
  final List<Food> foods;
  final String? instructions;
  final int caloriesApprox;
  final String frequency;
  final List<String> daysOfWeek;

  const Meal({
    required this.mealId,
    required this.name,
    required this.mealTime,
    required this.scheduledTime,
    this.description,
    required this.foods,
    this.instructions,
    required this.caloriesApprox,
    required this.frequency,
    required this.daysOfWeek,
  });

  factory Meal.fromJson(Map<String, dynamic> json) {
    return Meal(
      mealId: json['meal_id']?.toString() ?? '',

      name: json['name']?.toString() ?? '',

      mealTime: json['meal_time']?.toString() ?? '',

      scheduledTime: json['scheduled_time']?.toString() ?? '',

      description: json['description']?.toString(),

      foods: (json['foods'] as List<dynamic>? ?? [])
          .map((e) => Food.fromJson(e as Map<String, dynamic>))
          .toList(),

      instructions: json['instructions']?.toString(),

      caloriesApprox: json['calories_approx'] is int
          ? json['calories_approx']
          : int.tryParse(json['calories_approx']?.toString() ?? '0') ?? 0,

      frequency: json['frequency']?.toString() ?? 'daily',

      daysOfWeek: (json['days_of_week'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'meal_id': mealId,
      'name': name,
      'meal_time': mealTime,
      'scheduled_time': scheduledTime,
      'description': description,
      'foods': foods.map((e) => e.toJson()).toList(),
      'instructions': instructions,
      'calories_approx': caloriesApprox,
      'frequency': frequency,
      'days_of_week': daysOfWeek,
    };
  }

  Meal copyWith({
    String? mealId,
    String? name,
    String? mealTime,
    String? scheduledTime,
    String? description,
    List<Food>? foods,
    String? instructions,
    int? caloriesApprox,
    String? frequency,
    List<String>? daysOfWeek,
  }) {
    return Meal(
      mealId: mealId ?? this.mealId,
      name: name ?? this.name,
      mealTime: mealTime ?? this.mealTime,
      scheduledTime: scheduledTime ?? this.scheduledTime,
      description: description ?? this.description,
      foods: foods ?? this.foods,
      instructions: instructions ?? this.instructions,
      caloriesApprox: caloriesApprox ?? this.caloriesApprox,
      frequency: frequency ?? this.frequency,
      daysOfWeek: daysOfWeek ?? this.daysOfWeek,
    );
  }
}

class Food {
  final String name;
  final String? quantity;

  const Food({required this.name, this.quantity});

  factory Food.fromJson(Map<String, dynamic> json) {
    return Food(
      name: json['name']?.toString() ?? '',
      quantity: json['quantity']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {'name': name, 'quantity': quantity};
  }

  Food copyWith({String? name, String? quantity}) {
    return Food(name: name ?? this.name, quantity: quantity ?? this.quantity);
  }
}

class Guideline {
  final String category;
  final String title;
  final String description;

  const Guideline({
    required this.category,
    required this.title,
    required this.description,
  });

  factory Guideline.fromJson(dynamic json) {
    if (json == null) {
      return const Guideline(category: 'general', title: '', description: '');
    }

    if (json is String) {
      return Guideline(category: 'general', title: '', description: json);
    }

    return Guideline(
      category: json['category']?.toString() ?? 'general',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {'category': category, 'title': title, 'description': description};
  }

  Guideline copyWith({String? category, String? title, String? description}) {
    return Guideline(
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
    List<String> parse(dynamic value) {
      if (value == null) return [];

      if (value is List) {
        return value.map((e) => e.toString()).toList();
      }

      if (value is String) {
        return value.isEmpty ? [] : [value];
      }

      return [];
    }

    return CaregiverInstructions(
      communication: parse(json['communication']),
      rewardSystem: parse(json['reward_system']),
      routineSupport: parse(json['routine_support']),
      observationPoints: parse(json['observation_points']),
    );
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

class GeneratedDietPlan {
  final String draftId;
  final DietPlanModel plan;

  const GeneratedDietPlan({required this.draftId, required this.plan});

  factory GeneratedDietPlan.fromJson(Map<String, dynamic> json) {
    return GeneratedDietPlan(
      draftId: json['_id']?.toString() ?? '',
      plan: DietPlanModel.fromJson(
        Map<String, dynamic>.from({
          ...Map<String, dynamic>.from(
            json['structured_content'] as Map? ?? {},
          ),
          'updated_at': json['updated_at'],
        }),
      ),
    );
  }
}
