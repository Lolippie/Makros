import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

/// Évolution d'une série de mesures du corps (masse musculaire dans une
/// unité, ou un tour en cm). Suivi seulement : rien n'en dépend dans le
/// calcul des cibles.
class BodyTrend {
  const BodyTrend({
    required this.first,
    required this.latest,
    required this.firstDate,
    required this.latestDate,
    required this.changeOverWindow,
  });

  final double first;
  final double latest;
  final DateTime firstDate;
  final DateTime latestDate;

  double get changeSinceFirst => latest - first;

  /// Écart avec la dernière mesure prise au moins une fenêtre (30 jours par
  /// défaut) plus tôt ; null s'il n'y en a pas.
  final double? changeOverWindow;
}

/// Tendance de [points] (date de mesure, valeur), dans n'importe quel ordre.
/// Null sans mesure. [window] : 30 jours par défaut.
BodyTrend? bodyTrend(
  List<(DateTime, double)> points, {
  Duration window = const Duration(days: 30),
}) {
  if (points.isEmpty) return null;
  final sorted = [...points]..sort((a, b) => a.$1.compareTo(b.$1));
  final (latestDate, latest) = sorted.last;
  final limit = latestDate.subtract(window);
  double? before;
  for (final (date, value) in sorted) {
    if (date.isAfter(limit)) break;
    before = value;
  }
  return BodyTrend(
    first: sorted.first.$2,
    latest: latest,
    firstDate: sorted.first.$1,
    latestDate: latestDate,
    changeOverWindow: before == null ? null : latest - before,
  );
}

/// Tendance de la masse musculaire dans [unit] : les mesures de l'autre
/// unité sont ignorées (jamais converties).
BodyTrend? muscleMassTrend(
  List<MuscleMassHistory> entries,
  MuscleMassUnit unit, {
  Duration window = const Duration(days: 30),
}) => bodyTrend([
  for (final e in entries)
    if (e.unit == unit) (e.measuredAt, e.value),
], window: window);

/// Tendance d'un tour.
BodyTrend? measurementTrend(
  List<BodyMeasurement> entries,
  BodyMeasurementType type, {
  Duration window = const Duration(days: 30),
}) => bodyTrend([
  for (final e in entries)
    if (e.type == type) (e.measuredAt, e.centimeters),
], window: window);

/// Champs du profil qui entrent dans le calcul des cibles (USR-02).
enum ProfileField {
  birthDate,
  height,
  gender,
  activityLevel,
  pregnantOrBreastfeeding,
  maintenanceKcal,
  variesWithSport,
}

/// Champs modifiés entre [before] et [after] qui justifient de proposer un
/// recalcul des cibles. Vide : rien à proposer (prénom ou nom changés,
/// par exemple). Décision du 20 décembre 2026 : proposer, jamais imposer.
Set<ProfileField> profileChangesAffectingTargets(
  UserProfile before,
  UserProfile after,
) => {
  if (civilDay(before.birthDate) != civilDay(after.birthDate))
    ProfileField.birthDate,
  if ((before.height - after.height).abs() > 1e-9) ProfileField.height,
  if (before.gender != after.gender) ProfileField.gender,
  if (before.activityLevel != after.activityLevel) ProfileField.activityLevel,
  if (before.pregnantOrBreastfeeding != after.pregnantOrBreastfeeding)
    ProfileField.pregnantOrBreastfeeding,
  if (before.maintenanceKcal != after.maintenanceKcal)
    ProfileField.maintenanceKcal,
  if (before.variesWithSport != after.variesWithSport)
    ProfileField.variesWithSport,
};
