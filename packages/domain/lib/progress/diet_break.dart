import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

import 'measured_expenditure.dart';

/// Diet break (décision du 20 décembre 2026) : en sèche, si le poids
/// stagne depuis 3 semaines, l'app fait un constat et propose 10 jours au
/// maintien ([dietBreakDurationDays]). Le choix reste à l'utilisateur.

/// Période observée : les 21 derniers jours, aujourd'hui exclu.
const stallWindowDays = 21;

/// Stagnation : perte de moins de 0,1 kg par semaine (ou prise), selon la
/// pente des pesées.
const stallMaxLossKgPerWeek = 0.1;

/// Données minimales : 6 pesées sur au moins 14 jours de la période.
const minimumStallWeighIns = 6;
const minimumStallSpanDays = 14;

/// Constat de stagnation, à montrer avant de proposer le diet break.
class StallFinding {
  const StallFinding({
    required this.from,
    required this.to,
    required this.weightChangeKgPerWeek,
    required this.weighIns,
  });

  /// Période observée : de [from] (inclus) à [to] (exclu).
  final DateTime from;
  final DateTime to;

  /// Évolution du poids, en kg par semaine (négatif : perte).
  final double weightChangeKgPerWeek;
  final int weighIns;
}

/// Stagnation constatée au jour [today], ou null. Seulement pour une sèche
/// en cours depuis au moins 3 semaines, cible de poids non atteinte, hors
/// diet break, et sur une période qui commence après la fin du dernier diet
/// break (le poids remonte un peu pendant le maintien : eau et glycogène).
StallFinding? detectCutStall({
  required UserGoal goal,
  required List<WeightHistory> weights,
  required DateTime today,
}) {
  final day = civilDay(today);
  if (goal.type != GoalType.cut || goal.targetWeightAchieved) return null;
  if (goal.endDate != null && civilDay(goal.endDate!).isBefore(day)) {
    return null;
  }
  final from = day.subtract(const Duration(days: stallWindowDays));
  if (civilDay(goal.startDate).isAfter(from)) return null;
  final breakEnd = goal.dietBreakEndDate;
  if (breakEnd != null && breakEnd.isAfter(from)) return null;

  final trend = weightTrend(
    weights: weights,
    from: from,
    to: day,
    minimumWeighIns: minimumStallWeighIns,
    minimumSpanDays: minimumStallSpanDays,
  );
  if (trend == null) return null;
  final perWeek = trend.kgPerDay * 7;
  if (perWeek < -stallMaxLossKgPerWeek) return null;
  return StallFinding(
    from: from,
    to: day,
    weightChangeKgPerWeek: perWeek,
    weighIns: trend.weighIns,
  );
}

/// Après un diet break, le poids met environ une semaine à se stabiliser
/// (eau et glycogène).
const dietBreakSettlingDays = 7;

/// Vrai si la période de [from] (inclus) à [to] (exclu) touche un diet
/// break de [goal] ou les [dietBreakSettlingDays] jours qui le suivent :
/// la pente des pesées y reflète surtout de l'eau, la dépense mesurée
/// serait faussée (décision du 20 décembre 2026).
bool dietBreakDistortsWeights(UserGoal goal, DateTime from, DateTime to) {
  final start = goal.dietBreakStartDate;
  if (goal.type != GoalType.cut || start == null) return false;
  final settled = goal.dietBreakEndDate!.add(
    const Duration(days: dietBreakSettlingDays),
  );
  return civilDay(start).isBefore(civilDay(to)) &&
      settled.isAfter(civilDay(from));
}
