import 'package:makros_core/makros_core.dart';

import 'meal_item.dart';
import 'meal_type.dart';

/// Repas prévu pour un jour et un créneau (MEAL-06).
///
/// Décisions du 20 décembre 2026 :
/// - contenu : une recette (avec un nombre de portions) et/ou des aliments
///   libres ;
/// - rattaché à une date et un type de repas, indépendamment du planning
///   sportif ; plusieurs repas possibles par créneau ;
/// - un plan reste un plan : les bilans ne comptent que le journal. « Marquer
///   comme mangé » copie le plan dans un [Meal] (valeurs figées), dont
///   l'identifiant est gardé dans [eatenMealId].
class PlannedMeal {
  PlannedMeal({
    required this.id,
    required this.userId,
    required DateTime date,
    required this.type,
    this.name,
    this.recipeId,
    this.recipeServings,
    this.items = const [],
    this.eatenMealId,
    required this.createdAt,
    required this.updatedAt,
  }) : date = civilDay(date) {
    if ((recipeId == null) != (recipeServings == null)) {
      throw ArgumentError('Recette et nombre de portions vont ensemble.');
    }
    final servings = recipeServings;
    if (servings != null && !(servings.isFinite && servings > 0)) {
      throw ArgumentError.value(servings, 'recipeServings');
    }
    if (recipeId == null && items.isEmpty) {
      throw ArgumentError('Repas prévu vide : ni recette ni aliment.');
    }
  }

  final String id;
  final String userId;

  /// Jour civil.
  final DateTime date;
  final MealType type;
  final String? name;

  /// Recette prévue et nombre de portions (décimal : 1,5 portion possible).
  final String? recipeId;
  final double? recipeServings;

  /// Aliments libres (copies figées, comme dans le journal).
  final List<MealItem> items;

  /// Repas du journal créé par « marquer comme mangé ».
  final String? eatenMealId;

  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isEaten => eatenMealId != null;
}
