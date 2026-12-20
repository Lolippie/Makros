import 'food.dart';
import 'macros.dart';
import 'quantity_unit.dart';
import 'secondary_nutrients.dart';

/// Ingrédient d'un repas ou d'une recette.
///
/// Les informations nutritionnelles sont une **copie figée** de l'aliment au
/// moment de la saisie : corriger ou supprimer la fiche [Food] ne modifie
/// pas l'historique. [foodId] garde seulement la trace de l'origine.
class MealItem {
  final String id;
  final String foodId;
  final String foodName;
  final NutritionBasis nutritionBasis;

  /// Valeurs pour 100 g ou 100 ml selon [nutritionBasis] (copie figée).
  final Macros macrosPer100;
  final double quantity;
  final QuantityUnit unit;

  /// Taille d'une portion en g ou ml (copie figée), requise pour
  /// [QuantityUnit.serving].
  final double? servingSize;

  /// Sucres, graisses saturées et sel pour 100 g ou 100 ml (copie figée), ou
  /// null si l'étiquette ne les donne pas. Seuls ces trois champs sont
  /// gardés.
  final SecondaryNutrients? secondaryPer100;

  const MealItem({
    required this.id,
    required this.foodId,
    required this.foodName,
    this.nutritionBasis = NutritionBasis.per100g,
    required this.macrosPer100,
    required this.quantity,
    this.unit = QuantityUnit.gram,
    this.servingSize,
    this.secondaryPer100,
  });

  /// Crée un ingrédient en copiant les valeurs actuelles de [food].
  /// Sans [unit], la quantité est exprimée dans l'unité de référence de
  /// l'aliment (g ou ml).
  factory MealItem.fromFood({
    required String id,
    required Food food,
    required double quantity,
    QuantityUnit? unit,
  }) => MealItem(
    id: id,
    foodId: food.id,
    foodName: food.name,
    nutritionBasis: food.nutritionBasis,
    macrosPer100: food.macros,
    quantity: quantity,
    unit: unit ?? food.nutritionBasis.unit,
    servingSize: food.servingSize,
    secondaryPer100: food.secondaryNutrients,
  );

  /// Vrai si l'unité est utilisable avec la base nutritionnelle :
  /// g pour « pour 100 g », ml pour « pour 100 ml », portion si sa taille
  /// est connue. Une conversion g ↔ ml n'est jamais faite implicitement.
  bool get hasCompatibleUnit => switch (unit) {
    QuantityUnit.serving =>
      servingSize != null && servingSize!.isFinite && servingSize! > 0,
    QuantityUnit.gram => nutritionBasis == NutritionBasis.per100g,
    QuantityUnit.milliliter => nutritionBasis == NutritionBasis.per100ml,
  };

  /// Quantité dans l'unité de référence (g ou ml).
  double get baseQuantity {
    if (!hasCompatibleUnit) {
      throw StateError('Unité $unit incompatible avec $nutritionBasis.');
    }
    return unit == QuantityUnit.serving ? quantity * servingSize! : quantity;
  }

  Macros get macros => macrosPer100 * (baseQuantity / 100);
}
