import 'off_product.dart';
import 'open_food_facts_client.dart';

/// Résultats utilisables, les plus probables en tête.
///
/// Les fiches sans valeurs ou incohérentes sont retirées. Parmi celles qui
/// portent exactement le nom cherché (« Pomme » va de 0 à 455 kcal selon les
/// fiches), celles proches de la valeur médiane passent devant ; les autres
/// gardent l'ordre du moteur de recherche.
List<OffSearchHit> rankSearchHits(String query, List<OffSearchHit> hits) {
  final wanted = _key(query);
  final seen = <String>{};
  final usable = [
    for (final h in hits)
      if (h.macros != null &&
          isBarcode(h.barcode) &&
          seen.add(
            '${_key(h.displayName)}|${h.macros!.calories.round()}|'
            '${h.macros!.carbohydrates.round()}',
          ))
        h,
  ];
  final exact = [
    for (final h in usable)
      if (_key(h.name) == wanted) h,
  ];
  if (exact.length > 2) {
    final calories = [for (final h in exact) h.macros!.calories]..sort();
    final median = calories[calories.length ~/ 2];
    double gap(OffSearchHit h) => (h.macros!.calories - median).abs();
    exact.sort((a, b) => gap(a).compareTo(gap(b)));
  }
  return [
    ...exact,
    for (final h in usable)
      if (_key(h.name) != wanted) h,
  ];
}

/// Sans majuscules, ni « s » final de chaque mot.
String _key(String text) => text
    .toLowerCase()
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .map(
      (w) => w.length > 3 && w.endsWith('s') ? w.substring(0, w.length - 1) : w,
    )
    .join(' ');
