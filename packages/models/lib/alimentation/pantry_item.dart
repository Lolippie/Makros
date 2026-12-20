import 'food.dart';
import 'macros.dart';
import 'quantity_unit.dart';

/// Aliment disponible chez l'utilisateur (garde-manger), identifié par
/// (userId, foodId) : un aliment au plus par utilisateur.
///
/// Décisions du 20 décembre 2026 : quantité **facultative** (« j'ai du riz »
/// suffit), jamais décomptée automatiquement. Les valeurs nutritionnelles
/// sont une copie figée, comme dans le journal : le cache Open Food Facts
/// n'étant pas synchronisé, un autre appareil peut ne pas avoir la fiche.
class PantryItem {
  PantryItem({
    required this.userId,
    required this.foodId,
    required this.foodName,
    this.nutritionBasis = NutritionBasis.per100g,
    required this.macrosPer100,
    this.servingSize,
    QuantityUnit? unit,
    this.availableQuantity,
    required this.createdAt,
    required this.updatedAt,
  }) : unit = unit ?? nutritionBasis.unit {
    final valid = switch (this.unit) {
      QuantityUnit.serving =>
        servingSize != null && servingSize!.isFinite && servingSize! > 0,
      QuantityUnit.gram => nutritionBasis == NutritionBasis.per100g,
      QuantityUnit.milliliter => nutritionBasis == NutritionBasis.per100ml,
    };
    if (!valid) {
      throw ArgumentError(
        'Unité ${this.unit} incompatible avec $nutritionBasis.',
      );
    }
    final available = availableQuantity;
    if (available != null && !(available.isFinite && available >= 0)) {
      throw ArgumentError.value(available, 'availableQuantity');
    }
  }

  /// Copie les valeurs actuelles de [food].
  factory PantryItem.fromFood({
    required String userId,
    required Food food,
    QuantityUnit? unit,
    double? availableQuantity,
    required DateTime now,
  }) => PantryItem(
    userId: userId,
    foodId: food.id,
    foodName: food.name,
    nutritionBasis: food.nutritionBasis,
    macrosPer100: food.macros,
    servingSize: food.servingSize,
    unit: unit,
    availableQuantity: availableQuantity,
    createdAt: now,
    updatedAt: now,
  );

  final String userId;
  final String foodId;
  final String foodName;
  final NutritionBasis nutritionBasis;

  /// Valeurs pour 100 g ou 100 ml (copie figée).
  final Macros macrosPer100;
  final double? servingSize;

  /// Unité de compte : g / ml, ou portion (œuf, yaourt).
  final QuantityUnit unit;

  /// Quantité disponible dans [unit] ; null si non renseignée.
  final double? availableQuantity;

  final DateTime createdAt;
  final DateTime updatedAt;

  /// Quantité disponible en g ou ml ; null si non renseignée.
  double? get availableBaseQuantity {
    final available = availableQuantity;
    if (available == null) return null;
    return unit == QuantityUnit.serving ? available * servingSize! : available;
  }
}
