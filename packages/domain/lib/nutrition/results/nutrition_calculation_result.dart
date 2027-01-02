/// Estimations énergétiques moyennes pour un planning de sept jours.
/// Les résultats ne sont pas des mesures individuelles de dépense énergétique.
class NutritionCalculationResult {
  const NutritionCalculationResult({
    required this.restingEnergyExpenditureKcal,
    required this.dailyBaselineCaloriesKcal,
    required this.weeklyExerciseCaloriesKcal,
    required this.averageDailyExerciseCaloriesKcal,
    required this.maintenanceCaloriesKcal,
    required this.targetCaloriesKcal,
    required this.adjustmentPercentage,
    this.minimumCaloriesKcal = 0,
    this.floorApplied = false,
    this.maintenanceCorrectionKcal = 0,
    this.deficitBlocked = false,
  });

  /// Plancher de santé : dépense de repos, et au moins 1 200 kcal (femme)
  /// ou 1 500 kcal (homme). La cible ne descend jamais en dessous.
  final double minimumCaloriesKcal;

  /// La cible a été relevée au plancher : déficit demandé trop fort.
  final bool floorApplied;

  /// Correction du maintien par la dépense mesurée (bornée), en kcal/jour.
  final double maintenanceCorrectionKcal;

  /// Grossesse, allaitement ou IMC sous 18,5 : déficit non appliqué (maintien).
  final bool deficitBlocked;

  final double restingEnergyExpenditureKcal;
  final double dailyBaselineCaloriesKcal;
  final double weeklyExerciseCaloriesKcal;
  final double averageDailyExerciseCaloriesKcal;
  final double maintenanceCaloriesKcal;
  final double targetCaloriesKcal;

  /// Maintien selon la formule seule (journée et sport), même quand
  /// l'utilisateur en a indiqué un.
  double get formulaMaintenanceKcal =>
      dailyBaselineCaloriesKcal + averageDailyExerciseCaloriesKcal;

  /// Signé : négatif en cut, positif en bulk, nul en maintenance.
  final double adjustmentPercentage;
}
