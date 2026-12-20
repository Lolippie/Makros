import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

/// Dépense mesurée (décision du 20 décembre 2026) : apport saisi moyen
/// moins l'énergie stockée ou déstockée, déduite de la pente des pesées.
/// Comme l'apport vient du journal, une sous-déclaration régulière est
/// absorbée : la cible corrigée reste cohérente avec ce que l'on saisit.

/// Fenêtre analysée : 28 jours, aujourd'hui exclu.
const expenditureWindowDays = 28;

/// Données minimales : 14 jours saisis complets, 8 pesées sur au moins
/// 14 jours.
const minimumExpenditureLoggedDays = 14;
const minimumExpenditureWeighIns = 8;
const minimumExpenditureWeighInSpanDays = 14;

/// Énergie d'un kilo de masse corporelle perdu ou gagné (approximation
/// usuelle, mélange de gras et de tissu maigre).
const kcalPerKgBodyMass = 7700.0;

class MeasuredExpenditure {
  const MeasuredExpenditure({
    required this.kcalPerDay,
    required this.averageIntakeKcal,
    required this.weightChangeKgPerWeek,
    required this.loggedDays,
    required this.weighIns,
  });

  /// Dépense quotidienne mesurée.
  final double kcalPerDay;
  final double averageIntakeKcal;
  final double weightChangeKgPerWeek;
  final int loggedDays;
  final int weighIns;
}

/// Null si les données sont insuffisantes. [minimumDayCalories] : sous ce
/// total, une journée est jugée incomplète et ignorée.
MeasuredExpenditure? measureExpenditure({
  required List<Meal> meals,
  required List<WeightHistory> weights,
  required DateTime today,
  double minimumDayCalories = 0,
}) {
  final day = civilDay(today);
  final from = day.subtract(const Duration(days: expenditureWindowDays));
  bool inWindow(DateTime d) => !d.isBefore(from) && d.isBefore(day);

  final byDay = <DateTime, double>{};
  for (final meal in meals) {
    final d = civilDay(meal.date);
    if (!inWindow(d)) continue;
    byDay[d] = (byDay[d] ?? 0) + meal.totalMacros.calories;
  }
  final complete = byDay.values
      .where((kcal) => kcal > 0 && kcal >= minimumDayCalories)
      .toList();
  if (complete.length < minimumExpenditureLoggedDays) return null;

  final trend = weightTrend(
    weights: weights,
    from: from,
    to: day,
    minimumWeighIns: minimumExpenditureWeighIns,
    minimumSpanDays: minimumExpenditureWeighInSpanDays,
  );
  if (trend == null) return null;

  final intake = complete.reduce((a, b) => a + b) / complete.length;
  return MeasuredExpenditure(
    kcalPerDay: intake - trend.kgPerDay * kcalPerKgBodyMass,
    averageIntakeKcal: intake,
    weightChangeKgPerWeek: trend.kgPerDay * 7,
    loggedDays: complete.length,
    weighIns: trend.weighIns,
  );
}

/// Pente des moindres carrés des pesées de [from] (inclus) à [to] (exclu),
/// en kg par jour : robuste aux variations d'eau. Null avec moins de
/// [minimumWeighIns] pesées ou un écart de moins de [minimumSpanDays] jours
/// entre la première et la dernière.
({double kgPerDay, int weighIns})? weightTrend({
  required List<WeightHistory> weights,
  required DateTime from,
  required DateTime to,
  required int minimumWeighIns,
  required int minimumSpanDays,
}) {
  final start = civilDay(from);
  final end = civilDay(to);
  final points = [
    for (final w in weights)
      if (!civilDay(w.measuredAt).isBefore(start) &&
          civilDay(w.measuredAt).isBefore(end))
        (
          x: civilDay(w.measuredAt).difference(start).inDays.toDouble(),
          y: w.weight,
        ),
  ];
  if (points.isEmpty || points.length < minimumWeighIns) return null;
  final xs = points.map((p) => p.x);
  final span =
      xs.reduce((a, b) => a > b ? a : b) - xs.reduce((a, b) => a < b ? a : b);
  if (span < minimumSpanDays) return null;
  final n = points.length;
  final meanX = points.fold<double>(0, (s, p) => s + p.x) / n;
  final meanY = points.fold<double>(0, (s, p) => s + p.y) / n;
  var num = 0.0;
  var den = 0.0;
  for (final p in points) {
    num += (p.x - meanX) * (p.y - meanY);
    den += (p.x - meanX) * (p.x - meanX);
  }
  if (den == 0) return null;
  return (kgPerDay: num / den, weighIns: n);
}
