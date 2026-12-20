import 'package:drift/drift.dart';
import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

import '../database/converters.dart';
import '../database/makros_database.dart';
import 'meal_repository.dart';
import 'repository_support.dart';

/// Repas prévus (MEAL-06). Un plan n'entre jamais dans les bilans :
/// [markEaten] le copie dans le journal, [unmarkEaten] annule ce geste.
class PlannedMealRepository {
  PlannedMealRepository(this._db, {Clock clock = systemClock})
    : _clock = clock,
      _meals = MealRepository(_db, clock: clock);

  final MakrosDatabase _db;
  final Clock _clock;
  final MealRepository _meals;

  /// Crée ou remplace un repas prévu et ses aliments libres.
  Future<void> savePlan(PlannedMeal plan) => _db.transaction(() async {
    final now = _clock();
    final existing = await _row(plan.id);
    if (existing != null && existing.userId != plan.userId) {
      throw ArgumentError(
        'Le repas prévu ${plan.id} appartient à un autre '
        'profil.',
      );
    }
    final itemIds = <String>{};
    for (final item in plan.items) {
      if (!itemIds.add(item.id)) {
        throw ArgumentError('Aliment en double : ${item.id}.');
      }
    }

    await _db
        .into(_db.plannedMeals)
        .insertOnConflictUpdate(
          PlannedMealsCompanion.insert(
            id: plan.id,
            userId: plan.userId,
            date: civilDay(plan.date),
            type: plan.type,
            name: Value(plan.name),
            recipeId: Value(plan.recipeId),
            recipeServings: Value(plan.recipeServings),
            eatenMealId: Value(plan.eatenMealId),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            deletedAt: const Value(null),
            version: Value((existing?.version ?? 0) + 1),
          ),
        );

    await (_db.update(_db.plannedMealItems)..where(
          (i) =>
              i.plannedMealId.equals(plan.id) &
              i.id.isNotIn(itemIds) &
              i.deletedAt.isNull(),
        ))
        .write(_deletion(now));

    for (final (position, item) in plan.items.indexed) {
      final previous = await (_db.select(
        _db.plannedMealItems,
      )..where((i) => i.id.equals(item.id))).getSingleOrNull();
      final s = snapshotColumns(item);
      await _db
          .into(_db.plannedMealItems)
          .insertOnConflictUpdate(
            PlannedMealItemsCompanion.insert(
              id: item.id,
              plannedMealId: plan.id,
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
  });

  /// Repas prévus non supprimés d'un jour civil.
  Future<List<PlannedMeal>> plansOn(String userId, DateTime date) =>
      plansBetween(userId, date, date);

  /// Repas prévus non supprimés entre deux jours civils inclus.
  Future<List<PlannedMeal>> plansBetween(
    String userId,
    DateTime from,
    DateTime to,
  ) async {
    final rows =
        await (_db.select(_db.plannedMeals)
              ..where(
                (p) =>
                    p.userId.equals(userId) &
                    p.deletedAt.isNull() &
                    p.date.isBetweenValues(
                      formatCivilDay(from),
                      formatCivilDay(to),
                    ),
              )
              ..orderBy([
                (p) => OrderingTerm(expression: p.date),
                (p) => OrderingTerm(expression: p.createdAt),
              ]))
            .get();
    if (rows.isEmpty) return const [];
    final items =
        await (_db.select(_db.plannedMealItems)
              ..where(
                (i) =>
                    i.plannedMealId.isIn(rows.map((r) => r.id)) &
                    i.deletedAt.isNull(),
              )
              ..orderBy([(i) => OrderingTerm(expression: i.position)]))
            .get();
    final byPlan = <String, List<MealItem>>{};
    for (final row in items) {
      byPlan.putIfAbsent(row.plannedMealId, () => []).add(_toItem(row));
    }
    return [for (final row in rows) _toPlan(row, byPlan[row.id] ?? const [])];
  }

  /// Suppression logique d'un repas prévu et de ses aliments. Le repas du
  /// journal éventuellement créé reste : il a été mangé.
  Future<void> deletePlan(String planId) => _db.transaction(() async {
    final now = _clock();
    await (_db.update(
      _db.plannedMeals,
    )..where((p) => p.id.equals(planId) & p.deletedAt.isNull())).write(
      PlannedMealsCompanion.custom(
        deletedAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.plannedMeals.version + const Constant(1),
      ),
    );
    await (_db.update(_db.plannedMealItems)
          ..where((i) => i.plannedMealId.equals(planId) & i.deletedAt.isNull()))
        .write(_deletion(now));
  });

  /// « Marquer comme mangé » : enregistre [meal] (voir `mealFromPlan` du
  /// domaine) dans le journal et le relie au plan, dans une transaction.
  /// Comme tout repas, il révoque la validation manuelle du jour.
  Future<void> markEaten(String planId, Meal meal) => _db.transaction(() async {
    final plan = await _activeRow(planId);
    if (plan.eatenMealId != null) {
      throw StateError('Repas prévu $planId déjà marqué comme mangé.');
    }
    if (meal.userId != plan.userId || civilDay(meal.date) != plan.date) {
      throw ArgumentError('Le repas ne correspond pas au repas prévu.');
    }
    await _meals.saveMeal(meal);
    await _setEatenMeal(planId, meal.id);
  });

  /// Annule « marquer comme mangé » : le repas du journal est supprimé.
  Future<void> unmarkEaten(String planId) => _db.transaction(() async {
    final mealId = (await _activeRow(planId)).eatenMealId;
    if (mealId == null) return;
    await _meals.deleteMeal(mealId);
    await _setEatenMeal(planId, null);
  });

  Future<void> _setEatenMeal(String planId, String? mealId) =>
      (_db.update(_db.plannedMeals)..where((p) => p.id.equals(planId))).write(
        PlannedMealsCompanion.custom(
          eatenMealId: Variable(mealId),
          updatedAt: Constant(_clock()),
          version: _db.plannedMeals.version + const Constant(1),
        ),
      );

  Future<PlannedMealRow?> _row(String id) => (_db.select(
    _db.plannedMeals,
  )..where((p) => p.id.equals(id))).getSingleOrNull();

  Future<PlannedMealRow> _activeRow(String id) async {
    final row = await _row(id);
    if (row == null || row.deletedAt != null) {
      throw StateError('Repas prévu $id introuvable.');
    }
    return row;
  }

  Insertable<PlannedMealItemRow> _deletion(DateTime now) =>
      PlannedMealItemsCompanion.custom(
        deletedAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.plannedMealItems.version + const Constant(1),
      );

  static PlannedMeal _toPlan(PlannedMealRow row, List<MealItem> items) =>
      PlannedMeal(
        id: row.id,
        userId: row.userId,
        date: row.date,
        type: row.type,
        name: row.name,
        recipeId: row.recipeId,
        recipeServings: row.recipeServings,
        items: List.unmodifiable(items),
        eatenMealId: row.eatenMealId,
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
      );

  static MealItem _toItem(PlannedMealItemRow row) => mealItemFromColumns(
    id: row.id,
    foodId: row.foodId,
    foodName: row.foodName,
    basis: row.nutritionBasis,
    calories: row.calories,
    protein: row.protein,
    carbohydrates: row.carbohydrates,
    fat: row.fat,
    fiber: row.fiber,
    sugars: row.sugars,
    saturatedFat: row.saturatedFat,
    salt: row.salt,
    quantity: row.quantity,
    unit: row.unit,
    servingSize: row.servingSize,
  );
}
