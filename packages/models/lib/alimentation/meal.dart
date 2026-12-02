import 'macros.dart';
import 'meal_item.dart';
import 'meal_type.dart';

/// Repas consommé à une date (occurrence datée du journal).
/// [recipeId] indique la [Recipe] d'origine éventuelle ; ses ingrédients
/// sont copiés, donc modifier la recette ne change pas ce repas.
class Meal {
  final String id;
  final String userId;

  final DateTime date;
  final MealType type;

  final String? recipeId;
  final String? name;

  final List<MealItem> items;

  final DateTime createdAt;
  final DateTime updatedAt;

  const Meal({
    required this.id,
    required this.userId,
    required this.date,
    required this.type,
    this.recipeId,
    this.name,
    required this.items,
    required this.createdAt,
    required this.updatedAt,
  });

  Macros get totalMacros {
    return items.fold(Macros.zero, (total, item) => total + item.macros);
  }
}
