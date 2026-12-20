import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

import '../nutrition/secondary_nutrition_service.dart';

/// Repères secondaires du tableau de bord (décisions du 20 décembre 2026) :
/// sel, sucres, graisses saturées et fibres en moyenne par jour saisi,
/// comparés aux repères (OMS, ANSES), sans jugement.
///
/// Les étiquettes ne donnent pas toujours ces valeurs : la moyenne ne
/// compte que les aliments où elle est connue. [NutrientAverage.coverage]
/// dit quelle part des calories est couverte ; sous
/// [minimumSecondaryCoverage], la moyenne n'est pas donnée.
const minimumSecondaryCoverage = 0.8;

class NutrientAverage {
  const NutrientAverage({
    required this.gramsPerDay,
    required this.coverage,
    required this.reference,
    required this.comparison,
  });

  /// Grammes par jour saisi ; null si la couverture est insuffisante. Si
  /// [coverage] < 1, c'est un minimum (aliments sans valeur non comptés).
  final double? gramsPerDay;

  /// Part des calories des aliments dont la valeur est connue (0 à 1).
  final double coverage;

  /// Repère : maximum (sel, graisses saturées) ou objectif (fibres) ;
  /// null pour les sucres totaux (le repère de l'OMS porte sur les sucres
  /// libres, que les étiquettes ne donnent pas).
  final double? reference;
  final NutritionComparison comparison;
}

class SecondaryIntakeSummary {
  const SecondaryIntakeSummary({
    required this.loggedDays,
    required this.salt,
    required this.sugars,
    required this.saturatedFat,
    required this.fiber,
  });

  /// Jours avec au moins un repas saisi.
  final int loggedDays;

  /// Maximum : 5 g par jour (OMS).
  final NutrientAverage salt;

  /// Sucres totaux, sans repère.
  final NutrientAverage sugars;

  /// Maximum : 10 % des calories consommées (OMS).
  final NutrientAverage saturatedFat;

  /// Objectif : 30 g par jour (ANSES).
  final NutrientAverage fiber;
}

/// Moyennes de [meals] (une période de jours passés).
SecondaryIntakeSummary secondaryIntake({
  required List<Meal> meals,
  SecondaryNutritionService service = const SecondaryNutritionService(),
}) {
  final days = <DateTime>{};
  var totalKcal = 0.0;
  final grams = {for (final n in _Nutrient.values) n: 0.0};
  final knownKcal = {for (final n in _Nutrient.values) n: 0.0};
  for (final meal in meals) {
    for (final item in meal.items) {
      if (!item.hasCompatibleUnit) continue;
      final kcal = item.macros.calories;
      if (kcal <= 0) continue;
      days.add(civilDay(meal.date));
      totalKcal += kcal;
      final factor = item.baseQuantity / 100;
      for (final n in _Nutrient.values) {
        final per100 = n.per100(item);
        if (per100 == null) continue;
        grams[n] = grams[n]! + per100 * factor;
        knownKcal[n] = knownKcal[n]! + kcal;
      }
    }
  }

  final reference = service.calculate(
    targetCalories: days.isEmpty ? 1 : totalKcal / days.length,
  );
  NutrientAverage average(_Nutrient n, double? ref) {
    final coverage = totalKcal == 0 ? 0.0 : knownKcal[n]! / totalKcal;
    final value = days.isEmpty || coverage < minimumSecondaryCoverage
        ? null
        : grams[n]! / days.length;
    return NutrientAverage(
      gramsPerDay: value,
      coverage: coverage,
      reference: ref,
      comparison: service.compareToReference(consumed: value, reference: ref),
    );
  }

  return SecondaryIntakeSummary(
    loggedDays: days.length,
    salt: average(_Nutrient.salt, reference.salt),
    sugars: average(_Nutrient.sugars, null),
    saturatedFat: average(
      _Nutrient.saturatedFat,
      days.isEmpty ? null : reference.saturatedFat,
    ),
    fiber: average(_Nutrient.fiber, reference.fiber),
  );
}

enum _Nutrient {
  salt,
  sugars,
  saturatedFat,
  fiber;

  double? per100(MealItem item) => switch (this) {
    salt => item.secondaryPer100?.salt,
    sugars => item.secondaryPer100?.sugars,
    saturatedFat => item.secondaryPer100?.saturatedFat,
    fiber => item.macrosPer100.fiber,
  };
}
