import 'package:drift/drift.dart';
import 'package:makros_models/models.dart';

import '../database/makros_database.dart';
import 'repository_support.dart';

/// Recettes : ingrédients (copies figées), étapes et portions.
class RecipeRepository {
  RecipeRepository(this._db, {Clock clock = systemClock}) : _clock = clock;

  final MakrosDatabase _db;
  final Clock _clock;

  Future<void> saveRecipe(Recipe recipe) => _db.transaction(() async {
    if (recipe.name.trim().isEmpty || recipe.servings <= 0) {
      throw ArgumentError('Recette invalide : ${recipe.id}.');
    }
    final ingredientIds = recipe.ingredients.map((i) => i.id).toSet();
    final stepIds = recipe.steps.map((s) => s.id).toSet();
    if (ingredientIds.length != recipe.ingredients.length ||
        stepIds.length != recipe.steps.length) {
      throw ArgumentError('Ingrédient ou étape en double : ${recipe.id}.');
    }
    final now = _clock();
    final existing = await (_db.select(
      _db.recipes,
    )..where((r) => r.id.equals(recipe.id))).getSingleOrNull();
    if (existing != null && existing.userId != recipe.userId) {
      throw ArgumentError('Recette ${recipe.id} d’un autre utilisateur.');
    }
    await _db
        .into(_db.recipes)
        .insertOnConflictUpdate(
          RecipesCompanion.insert(
            id: recipe.id,
            userId: recipe.userId,
            name: recipe.name.trim(),
            description: Value(recipe.description),
            servings: Value(recipe.servings),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            deletedAt: const Value(null),
            version: Value((existing?.version ?? 0) + 1),
          ),
        );

    await (_db.update(_db.recipeIngredients)..where(
          (i) =>
              i.recipeId.equals(recipe.id) &
              i.id.isNotIn(ingredientIds) &
              i.deletedAt.isNull(),
        ))
        .write(
          RecipeIngredientsCompanion.custom(
            deletedAt: Constant(now),
            updatedAt: Constant(now),
            version: _db.recipeIngredients.version + const Constant(1),
          ),
        );
    for (final (position, item) in recipe.ingredients.indexed) {
      final previous = await (_db.select(
        _db.recipeIngredients,
      )..where((i) => i.id.equals(item.id))).getSingleOrNull();
      final s = snapshotColumns(item);
      await _db
          .into(_db.recipeIngredients)
          .insertOnConflictUpdate(
            RecipeIngredientsCompanion.insert(
              id: item.id,
              recipeId: recipe.id,
              position: position,
              foodId: s.foodId,
              foodName: s.foodName,
              nutritionBasis: s.basis,
              calories: s.calories,
              protein: s.protein,
              carbohydrates: s.carbohydrates,
              fat: s.fat,
              fiber: Value(s.fiber),
              sugars: Value(s.sugars),
              saturatedFat: Value(s.saturatedFat),
              salt: Value(s.salt),
              quantity: s.quantity,
              unit: s.unit,
              servingSize: Value(s.servingSize),
              createdAt: previous?.createdAt ?? now,
              updatedAt: now,
              deletedAt: const Value(null),
              version: Value((previous?.version ?? 0) + 1),
            ),
          );
    }

    await (_db.update(_db.recipeSteps)..where(
          (s) =>
              s.recipeId.equals(recipe.id) &
              s.id.isNotIn(stepIds) &
              s.deletedAt.isNull(),
        ))
        .write(
          RecipeStepsCompanion.custom(
            deletedAt: Constant(now),
            updatedAt: Constant(now),
            version: _db.recipeSteps.version + const Constant(1),
          ),
        );
    for (final step in recipe.steps) {
      final previous = await (_db.select(
        _db.recipeSteps,
      )..where((s) => s.id.equals(step.id))).getSingleOrNull();
      await _db
          .into(_db.recipeSteps)
          .insertOnConflictUpdate(
            RecipeStepsCompanion.insert(
              id: step.id,
              recipeId: recipe.id,
              position: step.order,
              description: step.description,
              durationMinutes: Value(step.durationMinutes),
              createdAt: previous?.createdAt ?? now,
              updatedAt: now,
              deletedAt: const Value(null),
              version: Value((previous?.version ?? 0) + 1),
            ),
          );
    }
  });

  Future<List<Recipe>> recipes(String userId) async {
    final rows =
        await (_db.select(_db.recipes)
              ..where((r) => r.userId.equals(userId) & r.deletedAt.isNull())
              ..orderBy([
                (r) => OrderingTerm(expression: r.name.collate(Collate.noCase)),
              ]))
            .get();
    return [for (final row in rows) await _load(row)];
  }

  Future<Recipe?> recipe(String id) async {
    final row = await (_db.select(
      _db.recipes,
    )..where((r) => r.id.equals(id) & r.deletedAt.isNull())).getSingleOrNull();
    return row == null ? null : _load(row);
  }

  Future<void> deleteRecipe(String id) => _db.transaction(() async {
    final now = _clock();
    await (_db.update(
      _db.recipes,
    )..where((r) => r.id.equals(id) & r.deletedAt.isNull())).write(
      RecipesCompanion.custom(
        deletedAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.recipes.version + const Constant(1),
      ),
    );
    await (_db.update(
      _db.recipeIngredients,
    )..where((i) => i.recipeId.equals(id) & i.deletedAt.isNull())).write(
      RecipeIngredientsCompanion.custom(
        deletedAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.recipeIngredients.version + const Constant(1),
      ),
    );
    await (_db.update(
      _db.recipeSteps,
    )..where((s) => s.recipeId.equals(id) & s.deletedAt.isNull())).write(
      RecipeStepsCompanion.custom(
        deletedAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.recipeSteps.version + const Constant(1),
      ),
    );
  });

  Future<Recipe> _load(RecipeRow row) async {
    final ingredients =
        await (_db.select(_db.recipeIngredients)
              ..where((i) => i.recipeId.equals(row.id) & i.deletedAt.isNull())
              ..orderBy([(i) => OrderingTerm(expression: i.position)]))
            .get();
    final steps =
        await (_db.select(_db.recipeSteps)
              ..where((s) => s.recipeId.equals(row.id) & s.deletedAt.isNull())
              ..orderBy([(s) => OrderingTerm(expression: s.position)]))
            .get();
    return Recipe(
      id: row.id,
      userId: row.userId,
      name: row.name,
      description: row.description,
      servings: row.servings,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      ingredients: [
        for (final i in ingredients)
          mealItemFromColumns(
            id: i.id,
            foodId: i.foodId,
            foodName: i.foodName,
            basis: i.nutritionBasis,
            calories: i.calories,
            protein: i.protein,
            carbohydrates: i.carbohydrates,
            fat: i.fat,
            fiber: i.fiber,
            sugars: i.sugars,
            saturatedFat: i.saturatedFat,
            salt: i.salt,
            quantity: i.quantity,
            unit: i.unit,
            servingSize: i.servingSize,
          ),
      ],
      steps: [
        for (final s in steps)
          RecipeStep(
            id: s.id,
            description: s.description,
            durationMinutes: s.durationMinutes,
            order: s.position,
          ),
      ],
    );
  }
}
