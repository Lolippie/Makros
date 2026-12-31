import 'package:makros_models/models.dart';

import 'text.dart';

/// Somme d'un nutriment que les étiquettes ne donnent pas toujours.
class PartialSum {
  const PartialSum(this.value, {required this.known, required this.complete});

  final double value;

  /// Au moins une valeur connue (ou rien à additionner).
  final bool known;

  /// Faux : [value] est un minimum.
  final bool complete;

  String get label =>
      !known ? 'inconnu' : '${complete ? '' : 'min. '}${formatNumber(value)} g';
}

/// Valeurs nutritionnelles d'un ensemble d'aliments.
class Nutrients {
  Nutrients(Iterable<MealItem> source)
    : _items = [
        for (final i in source)
          if (i.hasCompatibleUnit) i,
      ];

  final List<MealItem> _items;

  late final Macros macros = _items.fold(Macros.zero, (t, i) => t + i.macros);
  double get kcal => macros.calories;
  double get protein => macros.protein;
  double get carbs => macros.carbohydrates;
  double get fat => macros.fat;

  late final fiber = _sum((i) => i.macrosPer100.fiber);
  late final sugars = _sum((i) => i.secondaryPer100?.sugars);
  late final saturatedFat = _sum((i) => i.secondaryPer100?.saturatedFat);
  late final salt = _sum((i) => i.secondaryPer100?.salt);

  /// Part des calories (0 à 100) apportée par [grams] à [kcalPerGram].
  int energyShare(double grams, int kcalPerGram) {
    final total = carbs * 4 + protein * 4 + fat * 9;
    return total <= 0 ? 0 : (grams * kcalPerGram / total * 100).round();
  }

  PartialSum _sum(double? Function(MealItem) per100) {
    var value = 0.0;
    var known = 0;
    for (final item in _items) {
      final v = per100(item);
      if (v == null) continue;
      value += v * item.baseQuantity / 100;
      known++;
    }
    return PartialSum(
      value,
      known: known > 0 || _items.isEmpty,
      complete: known == _items.length,
    );
  }
}

/// « G 35 g, P 8 g, L 4 g ».
String shortMacros(Nutrients n) =>
    'G ${formatNumber(n.carbs)} g, P ${formatNumber(n.protein)} g, '
    'L ${formatNumber(n.fat)} g';
