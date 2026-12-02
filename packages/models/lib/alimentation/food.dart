import 'food_category.dart';
import 'macros.dart';
import 'nutritional_category.dart';
import 'quantity_unit.dart';

class Food {
  final String id;
  final String name;
  final String? barcode;
  final String? imageUrl;

  /// Valeurs pour 100 g ou 100 ml selon [nutritionBasis].
  final Macros macros;
  final NutritionBasis nutritionBasis;

  /// Taille d'une portion en g ou ml (selon [nutritionBasis]), si connue.
  final double? servingSize;

  final String? buyingPlaceBrandId;

  final FoodCategory? foodCategory;
  final List<NutritionalCategory>? nutritionalCategories;

  const Food({
    required this.id,
    required this.name,
    this.buyingPlaceBrandId,
    this.barcode,
    this.imageUrl,
    required this.macros,
    this.nutritionBasis = NutritionBasis.per100g,
    this.servingSize,
    this.foodCategory,
    this.nutritionalCategories,
  });
}
