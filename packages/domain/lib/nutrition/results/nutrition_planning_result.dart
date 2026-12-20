import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

import 'macro_calculation_result.dart';
import 'nutrition_calculation_result.dart';
import 'nutrition_target_distribution_result.dart';

/// Entrées du bilan journalier issues du planning : la journée planifiée
/// portant sa cible, et le statut de faisabilité de cette cible.
typedef PlannedDailyInput = ({
  PlannedActiveDay plannedDay,
  MacroCalculationStatus macroStatus,
});

/// Résultat d'un planning hebdomadaire. Les journées sont exposées par
/// [distribution] et restent immuables.
class NutritionPlanningResult {
  const NutritionPlanningResult({
    required this.calculation,
    required this.distribution,
    required this.usesTransition,
    this.usesDietBreak = false,
  });

  final NutritionCalculationResult calculation;
  final NutritionTargetDistributionResult distribution;
  final bool usesTransition;

  /// Au moins un jour de la semaine est en diet break (cible au maintien).
  final bool usesDietBreak;

  bool get isFeasible => distribution.isFeasible;
  List<DailyNutritionTarget> get days => distribution.days;
  double get weeklyEnergyBudgetKcal => distribution.weeklyEnergyBudgetKcal;

  /// Prépare les entrées de `DailyNutritionService.calculate` pour [date].
  ///
  /// [plannedDay] est la journée saisie (séances, notes), ou null pour un jour
  /// sans activité prévue : une journée vide est alors créée. La cible du
  /// planning remplace `targetMacros` ; elle vaut null pour un jour invalide
  /// (règle A2), ce qui déclenche le fallback du bilan.
  PlannedDailyInput dailyInputFor(
    DateTime date, {
    PlannedActiveDay? plannedDay,
    String weekPlanId = '',
  }) {
    final day = civilDay(date);
    final target = days.where((d) => civilDay(d.date) == day).firstOrNull;
    if (target == null) {
      throw ArgumentError.value(date, 'date', 'hors de la semaine planifiée');
    }
    if (plannedDay != null && civilDay(plannedDay.date) != day) {
      throw ArgumentError('La journée planifiée ne correspond pas à $date.');
    }
    return (
      plannedDay: PlannedActiveDay(
        id: plannedDay?.id ?? 'planned-${day.toIso8601String()}',
        weekPlanId: plannedDay?.weekPlanId ?? weekPlanId,
        date: plannedDay?.date ?? day,
        sessions: plannedDay?.sessions ?? const [],
        notes: plannedDay?.notes,
        targetMacros: target.targetMacros,
      ),
      macroStatus: target.macroStatus,
    );
  }
}
