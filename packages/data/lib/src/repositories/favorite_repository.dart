import 'package:drift/drift.dart';
import 'package:makros_models/models.dart';

import '../database/makros_database.dart';
import 'repository_support.dart';

/// Favoris : aliments (FOOD-04) et recettes (MEAL-04). Retirer puis
/// remettre un favori réutilise sa ligne (suppression logique synchronisée).
class FavoriteRepository {
  FavoriteRepository(this._db, {Clock clock = systemClock}) : _clock = clock;

  final MakrosDatabase _db;
  final Clock _clock;

  /// Ajoute l'aliment ou met à jour sa copie.
  Future<void> addFood(FavoriteFood favorite) => _db.transaction(() async {
    final now = _clock();
    final existing = await _foodRow(favorite.userId, favorite.foodId);
    final m = favorite.macrosPer100;
    await _db
        .into(_db.favoriteFoods)
        .insertOnConflictUpdate(
          FavoriteFoodsCompanion.insert(
            userId: favorite.userId,
            foodId: favorite.foodId,
            foodName: favorite.foodName.trim(),
            nutritionBasis: favorite.nutritionBasis,
            calories: m.calories,
            protein: m.protein,
            carbohydrates: m.carbohydrates,
            fat: m.fat,
            fiber: Value(m.fiber),
            servingSize: Value(favorite.servingSize),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            deletedAt: const Value(null),
            version: Value((existing?.version ?? 0) + 1),
          ),
        );
  });

  Future<void> removeFood(String userId, String foodId) async {
    final now = _clock();
    await (_db.update(_db.favoriteFoods)..where(
          (f) =>
              f.userId.equals(userId) &
              f.foodId.equals(foodId) &
              f.deletedAt.isNull(),
        ))
        .write(
          FavoriteFoodsCompanion.custom(
            deletedAt: Constant(now),
            updatedAt: Constant(now),
            version: _db.favoriteFoods.version + const Constant(1),
          ),
        );
  }

  /// Aliments favoris, par nom.
  Future<List<FavoriteFood>> foods(String userId) async {
    final rows =
        await (_db.select(_db.favoriteFoods)
              ..where((f) => f.userId.equals(userId) & f.deletedAt.isNull())
              ..orderBy([
                (f) => OrderingTerm(
                  expression: f.foodName.collate(Collate.noCase),
                ),
              ]))
            .get();
    return [for (final row in rows) _toFood(row)];
  }

  Future<void> addRecipe(String userId, String recipeId) =>
      _db.transaction(() async {
        final now = _clock();
        final existing = await _recipeRow(userId, recipeId);
        if (existing != null && existing.deletedAt == null) return;
        await _db
            .into(_db.favoriteRecipes)
            .insertOnConflictUpdate(
              FavoriteRecipesCompanion.insert(
                userId: userId,
                recipeId: recipeId,
                createdAt: existing?.createdAt ?? now,
                updatedAt: now,
                deletedAt: const Value(null),
                version: Value((existing?.version ?? 0) + 1),
              ),
            );
      });

  Future<void> removeRecipe(String userId, String recipeId) async {
    final now = _clock();
    await (_db.update(_db.favoriteRecipes)..where(
          (f) =>
              f.userId.equals(userId) &
              f.recipeId.equals(recipeId) &
              f.deletedAt.isNull(),
        ))
        .write(
          FavoriteRecipesCompanion.custom(
            deletedAt: Constant(now),
            updatedAt: Constant(now),
            version: _db.favoriteRecipes.version + const Constant(1),
          ),
        );
  }

  /// Recettes favorites (marques seules ; une recette supprimée peut y
  /// rester : à ignorer à l'affichage).
  Future<List<FavoriteRecipe>> recipes(String userId) async {
    final rows =
        await (_db.select(_db.favoriteRecipes)
              ..where((f) => f.userId.equals(userId) & f.deletedAt.isNull())
              ..orderBy([(f) => OrderingTerm(expression: f.createdAt)]))
            .get();
    return [
      for (final row in rows)
        FavoriteRecipe(
          userId: row.userId,
          recipeId: row.recipeId,
          createdAt: row.createdAt,
          updatedAt: row.updatedAt,
        ),
    ];
  }

  Future<FavoriteFoodRow?> _foodRow(String userId, String foodId) =>
      (_db.select(_db.favoriteFoods)
            ..where((f) => f.userId.equals(userId) & f.foodId.equals(foodId)))
          .getSingleOrNull();

  Future<FavoriteRecipeRow?> _recipeRow(String userId, String recipeId) =>
      (_db.select(_db.favoriteRecipes)..where(
            (f) => f.userId.equals(userId) & f.recipeId.equals(recipeId),
          ))
          .getSingleOrNull();

  static FavoriteFood _toFood(FavoriteFoodRow row) => FavoriteFood(
    userId: row.userId,
    foodId: row.foodId,
    foodName: row.foodName,
    nutritionBasis: row.nutritionBasis,
    macrosPer100: Macros(
      calories: row.calories,
      protein: row.protein,
      carbohydrates: row.carbohydrates,
      fat: row.fat,
      fiber: row.fiber,
    ),
    servingSize: row.servingSize,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
  );
}
