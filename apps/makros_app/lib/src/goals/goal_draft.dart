import 'package:makros_application/makros_application.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import 'goal_text.dart';
import 'profile_state.dart';

/// Réponses du parcours, gardées en mémoire jusqu'au dernier bouton.
class GoalDraft {
  GoalDraft(this.state)
    : birthDate = state.profile?.birthDate,
      gender = state.profile?.gender,
      height = state.profile?.height,
      weight = state.weight?.weight,
      pregnant = state.profile?.pregnantOrBreastfeeding ?? false,
      level = state.profile?.activityLevel,
      maintenance = state.profile?.maintenanceKcal,
      sport = state.sport,
      type = state.goal?.type,
      percent =
          state.goal?.calorieAdjustmentPercentage ??
          state.goal?.type.defaultPace ??
          0,
      targetWeight = state.goal?.targetWeight,
      _protein = state.goal?.proteinGramsPerKg,
      _fat = state.goal?.fatGramsPerKg;

  final ProfileState state;
  DateTime? birthDate;
  Gender? gender;
  double? height;
  double? weight;
  bool pregnant;
  ActivityLevel? level;
  double? maintenance;
  List<UsualSport> sport;
  GoalType? type;
  double percent;
  double? targetWeight;
  double? _protein;
  double? _fat;

  /// Une répartition choisie ne vaut que pour l'objectif où elle l'a été.
  void choose(GoalType value) {
    if (type == value) return;
    type = value;
    percent = value.defaultPace;
    targetWeight = null;
    _protein = _fat = null;
  }

  /// Corps et journée déjà renseignés.
  UserProfile get profile => UserProfile(
    userId: state.userId,
    birthDate: birthDate!,
    height: height!,
    gender: gender!,
    activityLevel: level ?? ActivityLevel.sedentary,
    pregnantOrBreastfeeding: pregnant && gender == Gender.female,
    maintenanceKcal: maintenance,
    variesWithSport: state.profile?.variesWithSport ?? true,
    firstName: state.profile?.firstName,
    lastName: state.profile?.lastName,
    createdAt: state.profile?.createdAt ?? state.today,
    updatedAt: state.today,
  );

  UserGoal goal({String id = 'preview', double? percent}) {
    final kind = type ?? GoalType.maintenance;
    final maintains = kind == GoalType.maintenance;
    return UserGoal(
      id: id,
      userId: state.userId,
      type: kind,
      targetWeight: maintains ? null : targetWeight,
      calorieAdjustmentPercentage: maintains ? null : percent ?? this.percent,
      proteinGramsPerKg: _protein,
      fatGramsPerKg: _fat,
      startDate: state.today,
    );
  }

  /// Pesée d'aujourd'hui à enregistrer, ou null si le poids n'a pas changé.
  double? get newWeight => weight == state.weight?.weight ? null : weight;

  TargetPreview preview({double? percent}) => state.previewer.preview(
    profile: profile,
    goal: goal(percent: percent),
    weightKg: newWeight,
    sport: sport,
  );

  WeightLossBlock? get block => weightLossBlock(profile, weight!);

  String? get targetWeightProblem => targetWeight == null
      ? null
      : targetWeight! > maximumWeight
      ? 'Vérifie ce poids.'
      : targetWeightMessage(
          targetWeightIssue(
            type: type!,
            targetWeightKg: targetWeight,
            weightKg: weight!,
            heightCm: height!,
          ),
          height!,
        );
}

const minimumHeight = 120.0;
const maximumHeight = 230.0;
const minimumWeight = 30.0;
const maximumWeight = 300.0;

String? heightProblem(double? value) =>
    value != null && value >= minimumHeight && value <= maximumHeight
    ? null
    : 'Ta taille doit être entre 120 et 230 cm.';

String? weightProblem(double? value) =>
    value != null && value >= minimumWeight && value <= maximumWeight
    ? null
    : 'Ton poids doit être entre 30 et 300 kg.';

String? birthDateProblem(DateTime? value, DateTime today) {
  if (value == null) return 'Écris la date comme 14/03/1998.';
  final age = ageOn(value, today);
  return age < 0 || age > 110 ? 'Vérifie ta date de naissance.' : null;
}
