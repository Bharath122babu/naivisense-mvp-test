import 'package:naivisense/data/models/diet_plan.dart';

class EditableDietPlanModel {
  String? editVersion;
  String id;
  String childId;
  String draftId;
  String therapistId;
  String title;
  DateTime startDate;
  DateTime endDate;
  bool isActive;
  String? timezone;
  String? description;
  List<EditableMeal> meals;
  List<EditableGuideline> generalGuidelines;
  List<EditableGuideline> dos;
  List<EditableGuideline> donts;
  EditableCaregiverInstructions caregiverInstructions;
  List<EditableGuideline> safety;

  EditableDietPlanModel({
    this.editVersion,
    required this.id,
    required this.childId,
    required this.draftId,
    required this.therapistId,
    required this.title,
    required this.startDate,
    required this.endDate,
    required this.isActive,
    this.timezone,
    this.description,
    required this.meals,
    required this.generalGuidelines,
    required this.dos,
    required this.donts,
    required this.caregiverInstructions,
    required this.safety,
  });

  factory EditableDietPlanModel.fromModel(DietPlanModel model) {
    return EditableDietPlanModel(
      editVersion: model.editVersion,
      id: model.id,
      childId: model.childId,
      draftId: model.draftId,
      therapistId: model.therapistId,
      title: model.title,
      startDate: model.startDate,
      endDate: model.endDate,
      isActive: model.isActive,
      timezone: model.timezone,
      description: model.description,
      meals: model.meals.map(EditableMeal.fromModel).toList(),
      generalGuidelines: model.generalGuidelines
          .map(EditableGuideline.fromModel)
          .toList(),
      dos: model.dos.map(EditableGuideline.fromModel).toList(),
      donts: model.donts.map(EditableGuideline.fromModel).toList(),
      caregiverInstructions: EditableCaregiverInstructions.fromModel(
        model.caregiverInstructions,
      ),
      safety: model.safety.map(EditableGuideline.fromModel).toList(),
    );
  }

  DietPlanModel toModel() {
    return DietPlanModel(
      editVersion: editVersion,
      id: id,
      childId: childId,
      draftId: draftId,
      therapistId: therapistId,
      title: title,
      startDate: startDate,
      endDate: endDate,
      isActive: isActive,
      timezone: timezone,
      description: description,
      meals: meals.map((e) => e.toModel()).toList(),
      generalGuidelines: generalGuidelines.map((e) => e.toModel()).toList(),
      dos: dos.map((e) => e.toModel()).toList(),
      donts: donts.map((e) => e.toModel()).toList(),
      caregiverInstructions: caregiverInstructions.toModel(),
      safety: safety.map((e) => e.toModel()).toList(),
    );
  }

  Map<String, dynamic> toJson() => toModel().toJson();
}

class EditableMeal {
  String mealId;
  String name;
  String mealTime;
  String scheduledTime;
  String? description;
  List<EditableFood> foods;
  String? instructions;
  int caloriesApprox;
  String frequency;
  List<String> daysOfWeek;

  EditableMeal({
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

  static String _normalizeFrequency(String value) {
    switch (value.trim().toLowerCase()) {
      case "daily":
        return "Daily";

      case "alternate_days":
      case "alternate days":
        return "Alternate Days";

      case "weekly":
        return "Weekly";

      case "custom":
        return "Custom";

      default:
        return "Daily";
    }
  }

  static String _normalizeMealType(String value, String mealName) {
    switch (value.trim().toLowerCase()) {
      case "breakfast":
        return "Breakfast";

      case "lunch":
        return "Lunch";

      case "dinner":
        return "Dinner";

      case "snack":
        final name = mealName.toLowerCase();

        if (name.contains("morning")) {
          return "Morning Snack";
        }

        if (name.contains("evening")) {
          return "Evening Snack";
        }

        if (name.contains("bedtime")) {
          return "Bedtime";
        }

        return "Morning Snack";

      default:
        return "Breakfast";
    }
  }

  factory EditableMeal.fromModel(Meal meal) {
    return EditableMeal(
      mealId: meal.mealId,
      name: meal.name,
      mealTime: _normalizeMealType(meal.mealTime, meal.name),
      scheduledTime: meal.scheduledTime,
      description: meal.description,
      foods: meal.foods.map(EditableFood.fromModel).toList(),
      instructions: meal.instructions,
      caloriesApprox: meal.caloriesApprox,
      frequency: _normalizeFrequency(meal.frequency),
      daysOfWeek: List<String>.from(meal.daysOfWeek),
    );
  }

  Meal toModel() {
    String backendMealType() {
      switch (mealTime.trim().toLowerCase()) {
        case 'breakfast':
          return 'breakfast';

        case 'lunch':
          return 'lunch';

        case 'dinner':
          return 'dinner';

        case 'morning snack':
        case 'evening snack':
        case 'bedtime':
        case 'snack':
          return 'snack';

        default:
          return 'breakfast';
      }
    }

    String backendFrequency() {
      switch (frequency.trim().toLowerCase()) {
        case 'daily':
          return 'daily';

        case 'alternate days':
        case 'alternate_days':
          return 'alternate_days';

        case 'weekly':
          return 'weekly';

        case 'custom':
          return 'custom';

        default:
          return 'daily';
      }
    }

    return Meal(
      mealId: mealId,
      name: name,
      mealTime: backendMealType(),
      scheduledTime: scheduledTime,
      description: description,
      foods: foods.map((e) => e.toModel()).toList(),
      instructions: instructions,
      caloriesApprox: caloriesApprox,
      frequency: backendFrequency(),
      daysOfWeek: List<String>.from(daysOfWeek),
    );
  }
}

class EditableFood {
  String name;
  String quantity;

  EditableFood({this.name = "", this.quantity = ""});

  factory EditableFood.fromModel(Food food) {
    return EditableFood(name: food.name, quantity: food.quantity ?? "");
  }

  Food toModel() {
    return Food(name: name, quantity: quantity.isEmpty ? null : quantity);
  }
}

class EditableGuideline {
  String title;
  String description;
  String? category;

  EditableGuideline({this.title = "", this.description = "", this.category});

  factory EditableGuideline.fromModel(Guideline guideline) {
    return EditableGuideline(
      title: guideline.title,
      description: guideline.description,
      category: guideline.category,
    );
  }

  Guideline toModel() {
    return Guideline(
      title: title,
      description: description,
      category: category ?? "",
    );
  }
}

class EditableCaregiverInstructions {
  String communication;
  String rewardSystem;
  String routineSupport;
  String observationPoints;

  EditableCaregiverInstructions({
    this.communication = "",
    this.rewardSystem = "",
    this.routineSupport = "",
    this.observationPoints = "",
  });

  factory EditableCaregiverInstructions.fromModel(CaregiverInstructions? data) {
    return EditableCaregiverInstructions(
      communication: data?.communication.join('\n') ?? "",
      rewardSystem: data?.rewardSystem.join('\n') ?? "",
      routineSupport: data?.routineSupport.join('\n') ?? "",
      observationPoints: data?.observationPoints.join('\n') ?? "",
    );
  }

  List<String> _toList(String value) {
    return value
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  CaregiverInstructions toModel() {
    return CaregiverInstructions(
      communication: _toList(communication),
      rewardSystem: _toList(rewardSystem),
      routineSupport: _toList(routineSupport),
      observationPoints: _toList(observationPoints),
    );
  }
}
