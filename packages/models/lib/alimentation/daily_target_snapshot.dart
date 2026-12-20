import 'package:makros_core/makros_core.dart';

import 'macros.dart';

/// Faisabilité de la cible d'un jour (miroir de MacroCalculationStatus).
enum TargetFeasibility { valid, warning, invalid }

/// Cible nutritionnelle d'un jour, enregistrée au moment de la planification.
///
/// Les bilans s'appuient sur cet instantané : changer ensuite d'objectif, de
/// profil ou de poids ne réécrit pas les cibles des jours déjà commencés
/// (voir [DailyTargetFreezePolicy]).
class DailyTargetSnapshot {
  DailyTargetSnapshot({
    required this.userId,
    required DateTime date,
    required this.target,
    required this.feasibility,
    required this.caloriesKcal,
    required this.referenceCaloriesKcal,
    required this.exerciseCaloriesKcal,
    required this.calculationVersion,
    required this.computedAt,
    this.goalId,
    this.weekPlanId,
    this.weightKg,
  }) : date = civilDay(date) {
    if (weightKg != null && !(weightKg! > 0 && weightKg!.isFinite)) {
      throw ArgumentError.value(weightKg, 'weightKg', 'doit être positif');
    }
    if ((feasibility == TargetFeasibility.invalid) != (target == null)) {
      throw ArgumentError(
        'Cible présente pour valid/warning, absente pour invalid.',
      );
    }
  }

  final String userId;

  /// Jour civil.
  final DateTime date;

  /// Macros visées ; null si la journée est insuffisante (règle A2).
  final Macros? target;
  final TargetFeasibility feasibility;

  /// Énergie planifiée du jour (aussi renseignée pour un jour invalide).
  final double caloriesKcal;

  /// Calories applicables avant redistribution sportive.
  final double referenceCaloriesKcal;
  final double exerciseCaloriesKcal;

  /// Version des coefficients ayant servi au calcul (traçabilité).
  final String calculationVersion;
  final DateTime computedAt;
  final String? goalId;
  final String? weekPlanId;

  /// Poids (kg) ayant servi au calcul (tendance des pesées) ; sert à
  /// proposer un recalcul quand la tendance s'en écarte. Null si inconnu.
  final double? weightKg;
}

/// Règle de gel des cibles (décision du 3 décembre 2026) : la cible d'un
/// jour est figée dès que ce jour commence.
///
/// - jour futur : créé ou remplacé à chaque planification ;
/// - aujourd'hui : créé s'il n'existe pas, jamais remplacé ;
/// - jour passé : jamais écrit (pas de cible inventée après coup).
abstract final class DailyTargetFreezePolicy {
  static bool canWrite({
    required DateTime date,
    required DateTime today,
    required bool alreadyExists,
  }) {
    final day = civilDay(date);
    final current = civilDay(today);
    if (day.isAfter(current)) return true;
    if (day == current) return !alreadyExists;
    return false;
  }
}
