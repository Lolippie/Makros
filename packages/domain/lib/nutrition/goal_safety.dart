import 'package:makros_models/models.dart';

/// Garde-fous d'un objectif (décision du 2 janvier 2027). Non réglables.

/// Limite basse de la corpulence normale (OMS).
const minimumHealthyBmi = 18.5;

/// Poids (kg) à l'IMC [minimumHealthyBmi] pour cette taille.
double minimumHealthyWeightKg(double heightCm) =>
    minimumHealthyBmi * (heightCm / 100) * (heightCm / 100);

/// Raison de ne proposer aucune perte de poids.
enum WeightLossBlock { pregnancy, underweight }

WeightLossBlock? weightLossBlock(UserProfile profile, double weightKg) =>
    profile.pregnantOrBreastfeeding
    ? WeightLossBlock.pregnancy
    : weightKg < minimumHealthyWeightKg(profile.height)
    ? WeightLossBlock.underweight
    : null;

enum TargetWeightIssue {
  /// Sous l'IMC [minimumHealthyBmi].
  tooLow,

  /// Perte de gras vers un poids au moins égal au poids actuel.
  notBelowCurrent,

  /// Prise de muscle vers un poids au plus égal au poids actuel.
  notAboveCurrent,
}

/// Problème du poids visé, ou null (aussi sans poids visé et au maintien).
TargetWeightIssue? targetWeightIssue({
  required GoalType type,
  required double? targetWeightKg,
  required double weightKg,
  required double heightCm,
}) {
  final target = targetWeightKg;
  if (target == null) return null;
  return switch (type) {
    GoalType.maintenance => null,
    GoalType.cut when target < minimumHealthyWeightKg(heightCm) =>
      TargetWeightIssue.tooLow,
    GoalType.cut when target >= weightKg => TargetWeightIssue.notBelowCurrent,
    GoalType.bulk when target <= weightKg => TargetWeightIssue.notAboveCurrent,
    GoalType.cut || GoalType.bulk => null,
  };
}
