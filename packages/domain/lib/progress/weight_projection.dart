import 'results/weight_progress_result.dart';

enum WeightProjectionStatus {
  /// Pas de poids cible.
  noTarget,

  /// Tendance absente, ancienne ou trop courte.
  insufficientData,

  /// Déjà dans la zone cible.
  reached,

  /// Le poids évolue vers la cible : date estimée disponible.
  onTrack,

  /// Vers la cible, mais au-delà de [maxProjectionWeeks] : date indicative.
  tooFar,

  /// Le poids ne bouge presque pas.
  stalled,

  /// Le poids s'éloigne de la cible.
  wrongDirection,
}

/// Au-delà, la date n'a plus de sens : elle est signalée comme lointaine.
const maxProjectionWeeks = 104;

/// En dessous (kg/semaine, en valeur absolue), le poids est jugé stable.
const stalledWeeklyChangeKg = 0.05;

/// Incertitude relative sur la vitesse, pour la fourchette de dates.
const projectionSpeedUncertainty = 0.3;

/// Perte hebdomadaire au-delà de laquelle le rythme est signalé (part du
/// poids actuel) : 1 % par semaine.
const fastLossShareOfWeight = 0.01;

/// Estimation d'évolution vers le poids cible (NUT-07), en prolongeant la
/// tendance mesurée des pesées (décision du 20 décembre 2026). Une
/// estimation, jamais une promesse : la fourchette l'affiche.
class WeightProjection {
  const WeightProjection({
    required this.status,
    this.weeklyChangeKg,
    this.remainingKg,
    this.weeks,
    this.estimatedDate,
    this.earliestDate,
    this.latestDate,
    this.fastPace = false,
  });

  final WeightProjectionStatus status;
  final double? weeklyChangeKg;

  /// Cible − tendance actuelle.
  final double? remainingKg;

  /// Semaines estimées (onTrack, tooFar).
  final double? weeks;
  final DateTime? estimatedDate;

  /// Fourchette : vitesse ± [projectionSpeedUncertainty].
  final DateTime? earliestDate;
  final DateTime? latestDate;

  /// Perte plus rapide que 1 % du poids par semaine : à signaler (risque
  /// de perte musculaire, conseiller d'en parler à un professionnel).
  final bool fastPace;
}

WeightProjection projectWeight(WeightProgressResult progress) {
  final target = progress.targetWeightKg;
  if (target == null) {
    return const WeightProjection(status: WeightProjectionStatus.noTarget);
  }
  final remaining = progress.remainingToTargetKg;
  final weekly = progress.weeklyWeightChangeKg;
  final current = progress.currentTrendWeightKg;
  if (remaining == null ||
      weekly == null ||
      current == null ||
      !progress.isTrendFresh) {
    return WeightProjection(
      status: WeightProjectionStatus.insufficientData,
      remainingKg: remaining,
    );
  }
  final fast = weekly < 0 && -weekly > fastLossShareOfWeight * current;
  if (remaining.abs() <= progress.goalToleranceKg) {
    return WeightProjection(
      status: WeightProjectionStatus.reached,
      weeklyChangeKg: weekly,
      remainingKg: remaining,
      fastPace: fast,
    );
  }
  if (weekly.abs() < stalledWeeklyChangeKg) {
    return WeightProjection(
      status: WeightProjectionStatus.stalled,
      weeklyChangeKg: weekly,
      remainingKg: remaining,
    );
  }
  if (weekly.sign != remaining.sign) {
    return WeightProjection(
      status: WeightProjectionStatus.wrongDirection,
      weeklyChangeKg: weekly,
      remainingKg: remaining,
      fastPace: fast,
    );
  }

  final weeks = remaining / weekly;
  DateTime after(double w) =>
      progress.asOfDay.add(Duration(days: (w * 7).round()));
  return WeightProjection(
    status: weeks > maxProjectionWeeks
        ? WeightProjectionStatus.tooFar
        : WeightProjectionStatus.onTrack,
    weeklyChangeKg: weekly,
    remainingKg: remaining,
    weeks: weeks,
    estimatedDate: after(weeks),
    earliestDate: after(weeks / (1 + projectionSpeedUncertainty)),
    latestDate: after(weeks / (1 - projectionSpeedUncertainty)),
    fastPace: fast,
  );
}
