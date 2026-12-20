/// Unité d'une mesure de masse musculaire : telle qu'affichée par la
/// balance, jamais convertie (décision du 20 décembre 2026).
enum MuscleMassUnit { percent, kilogram }

/// Mesure de masse musculaire (BODY-03). Suivi seulement : n'entre pas dans
/// le calcul des cibles (impédancemétrie peu fiable).
class MuscleMassHistory {
  MuscleMassHistory({
    required this.id,
    required this.userId,
    required this.value,
    this.unit = MuscleMassUnit.percent,
    required this.measuredAt,
    this.measurementMethod,
    this.notes,
  }) {
    final max = unit == MuscleMassUnit.percent ? 100 : 300;
    if (!(value.isFinite && value > 0 && value < max)) {
      throw ArgumentError.value(value, 'value');
    }
  }

  final String id;
  final String userId;

  /// Valeur dans [unit] (% ou kg).
  final double value;
  final MuscleMassUnit unit;

  final DateTime measuredAt;

  /// Méthode utilisée (balance, DEXA…), facultative.
  final String? measurementMethod;
  final String? notes;
}
