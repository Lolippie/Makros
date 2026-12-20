import 'package:makros_models/models.dart';

/// Horloge injectée : les repositories n'appellent jamais DateTime.now()
/// directement, ce qui rend les tests déterministes.
typedef Clock = DateTime Function();

DateTime systemClock() => DateTime.now().toUtc();

/// Écriture concurrente détectée : la version en base ne correspond plus à
/// celle lue par l'appelant (autre appareil, synchronisation…).
class ConcurrentModificationException implements Exception {
  final String table;
  final String id;
  final int expectedVersion;
  final int? actualVersion;

  const ConcurrentModificationException({
    required this.table,
    required this.id,
    required this.expectedVersion,
    required this.actualVersion,
  });

  @override
  String toString() =>
      'ConcurrentModificationException($table/$id : attendu '
      'v$expectedVersion, trouvé v$actualVersion)';
}

/// Valeur accompagnée de sa version en base (verrou optimiste).
class Versioned<T> {
  final T value;
  final int version;
  const Versioned(this.value, this.version);
}

/// Copie figée d'un ingrédient → colonnes partagées par meal_items et
/// recipe_ingredients.
({
  String foodId,
  String foodName,
  NutritionBasis basis,
  double calories,
  double protein,
  double carbohydrates,
  double fat,
  double? fiber,
  double quantity,
  QuantityUnit unit,
  double? servingSize,
  double? sugars,
  double? saturatedFat,
  double? salt,
})
snapshotColumns(MealItem item) => (
  foodId: item.foodId,
  foodName: item.foodName,
  basis: item.nutritionBasis,
  calories: item.macrosPer100.calories,
  protein: item.macrosPer100.protein,
  carbohydrates: item.macrosPer100.carbohydrates,
  fat: item.macrosPer100.fat,
  fiber: item.macrosPer100.fiber,
  quantity: item.quantity,
  unit: item.unit,
  servingSize: item.servingSize,
  sugars: item.secondaryPer100?.sugars,
  saturatedFat: item.secondaryPer100?.saturatedFat,
  salt: item.secondaryPer100?.salt,
);

MealItem mealItemFromColumns({
  required String id,
  required String foodId,
  required String foodName,
  required NutritionBasis basis,
  required double calories,
  required double protein,
  required double carbohydrates,
  required double fat,
  required double? fiber,
  required double quantity,
  required QuantityUnit unit,
  required double? servingSize,
  double? sugars,
  double? saturatedFat,
  double? salt,
}) => MealItem(
  id: id,
  foodId: foodId,
  foodName: foodName,
  nutritionBasis: basis,
  macrosPer100: Macros(
    calories: calories,
    protein: protein,
    carbohydrates: carbohydrates,
    fat: fat,
    fiber: fiber,
  ),
  quantity: quantity,
  unit: unit,
  servingSize: servingSize,
  secondaryPer100: sugars == null && saturatedFat == null && salt == null
      ? null
      : SecondaryNutrients(
          sugars: sugars,
          saturatedFat: saturatedFat,
          salt: salt,
        ),
);
