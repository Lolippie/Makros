import 'package:drift/drift.dart';
import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

import '../database/converters.dart';
import '../database/makros_database.dart';
import 'repository_support.dart';

/// Repas consommés et validations manuelles d'un jour.
///
/// Règles (rapport technique, LOG-06) :
/// - enregistrer un repas révoque la validation manuelle du même jour,
///   dans la même transaction ;
/// - une journée ne peut être validée manuellement que sans repas ;
/// - toute suppression est logique, pour être propagée à la synchronisation.
class MealRepository {
  MealRepository(this._db, {Clock clock = systemClock}) : _clock = clock;

  final MakrosDatabase _db;
  final Clock _clock;

  /// Crée ou remplace un repas et ses ingrédients.
  Future<void> saveMeal(Meal meal) => _db.transaction(() async {
    final now = _clock();
    final existing = await (_db.select(
      _db.meals,
    )..where((m) => m.id.equals(meal.id))).getSingleOrNull();
    if (existing != null && existing.userId != meal.userId) {
      throw ArgumentError('Le repas ${meal.id} appartient à un autre profil.');
    }
    final itemIds = <String>{};
    for (final item in meal.items) {
      if (!itemIds.add(item.id)) {
        throw ArgumentError('Ingrédient en double : ${item.id}.');
      }
    }

    await _db
        .into(_db.meals)
        .insertOnConflictUpdate(
          MealsCompanion.insert(
            id: meal.id,
            userId: meal.userId,
            date: civilDay(meal.date),
            type: meal.type,
            recipeId: Value(meal.recipeId),
            name: Value(meal.name),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            deletedAt: const Value(null),
            version: Value((existing?.version ?? 0) + 1),
          ),
        );

    // Ingrédients retirés : suppression logique.
    await (_db.update(_db.mealItems)..where(
          (i) =>
              i.mealId.equals(meal.id) &
              i.id.isNotIn(itemIds) &
              i.deletedAt.isNull(),
        ))
        .write(
          MealItemsCompanion.custom(
            deletedAt: Constant(now),
            updatedAt: Constant(now),
            version: _db.mealItems.version + const Constant(1),
          ),
        );

    for (final (position, item) in meal.items.indexed) {
      final previous = await (_db.select(
        _db.mealItems,
      )..where((i) => i.id.equals(item.id))).getSingleOrNull();
      final s = snapshotColumns(item);
      await _db
          .into(_db.mealItems)
          .insertOnConflictUpdate(
            MealItemsCompanion.insert(
              id: item.id,
              mealId: meal.id,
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

    await _revokeManualValidation(meal.userId, meal.date, now);
  });

  /// Suppression logique d'un repas et de ses ingrédients.
  Future<void> deleteMeal(String mealId) => _db.transaction(() async {
    final now = _clock();
    await (_db.update(
      _db.meals,
    )..where((m) => m.id.equals(mealId) & m.deletedAt.isNull())).write(
      MealsCompanion.custom(
        deletedAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.meals.version + const Constant(1),
      ),
    );
    await (_db.update(
      _db.mealItems,
    )..where((i) => i.mealId.equals(mealId) & i.deletedAt.isNull())).write(
      MealItemsCompanion.custom(
        deletedAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.mealItems.version + const Constant(1),
      ),
    );
  });

  /// Repas non supprimés d'un utilisateur pour un jour civil.
  Future<List<Meal>> mealsOn(String userId, DateTime date) =>
      mealsBetween(userId, date, date);

  /// Repas non supprimés entre deux jours civils inclus.
  Future<List<Meal>> mealsBetween(
    String userId,
    DateTime from,
    DateTime to,
  ) async {
    final rows =
        await (_db.select(_db.meals)
              ..where(
                (m) =>
                    m.userId.equals(userId) &
                    m.deletedAt.isNull() &
                    m.date.isBetweenValues(
                      formatCivilDay(from),
                      formatCivilDay(to),
                    ),
              )
              ..orderBy([(m) => OrderingTerm(expression: m.date)]))
            .get();
    if (rows.isEmpty) return const [];
    final items =
        await (_db.select(_db.mealItems)
              ..where(
                (i) =>
                    i.mealId.isIn(rows.map((r) => r.id)) & i.deletedAt.isNull(),
              )
              ..orderBy([(i) => OrderingTerm(expression: i.position)]))
            .get();
    final byMeal = <String, List<MealItem>>{};
    for (final row in items) {
      byMeal.putIfAbsent(row.mealId, () => []).add(_toItem(row));
    }
    return [
      for (final row in rows)
        Meal(
          id: row.id,
          userId: row.userId,
          date: row.date,
          type: row.type,
          recipeId: row.recipeId,
          name: row.name,
          items: List.unmodifiable(byMeal[row.id] ?? const <MealItem>[]),
          createdAt: row.createdAt,
          updatedAt: row.updatedAt,
        ),
    ];
  }

  /// Déclare une journée traitée sans repas. Refusé si des repas existent :
  /// la validation manuelle n'est jamais une réussite (LOG-06).
  Future<void> setManualValidation(
    String userId,
    DateTime date, {
    required bool validated,
  }) => _db.transaction(() async {
    if (validated && (await mealsOn(userId, date)).isNotEmpty) {
      throw StateError('Journée avec repas : validation manuelle inutile.');
    }
    final now = _clock();
    final day = civilDay(date);
    final existing = await _validationRow(userId, day);
    await _db
        .into(_db.dailyValidations)
        .insertOnConflictUpdate(
          DailyValidationsCompanion.insert(
            userId: userId,
            date: day,
            manuallyValidated: Value(validated),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            deletedAt: const Value(null),
            version: Value((existing?.version ?? 0) + 1),
          ),
        );
  });

  Future<DailyNutritionValidation?> manualValidation(
    String userId,
    DateTime date,
  ) async {
    final row = await _validationRow(userId, civilDay(date));
    if (row == null || row.deletedAt != null) return null;
    return DailyNutritionValidation(
      userId: row.userId,
      date: row.date,
      manuallyValidated: row.manuallyValidated,
    );
  }

  Future<DailyValidationRow?> _validationRow(String userId, DateTime day) =>
      (_db.select(_db.dailyValidations)
            ..where((v) => v.userId.equals(userId) & v.date.equalsValue(day)))
          .getSingleOrNull();

  Future<void> _revokeManualValidation(
    String userId,
    DateTime date,
    DateTime now,
  ) async {
    await (_db.update(_db.dailyValidations)..where(
          (v) =>
              v.userId.equals(userId) &
              v.date.equalsValue(civilDay(date)) &
              v.manuallyValidated.equals(true),
        ))
        .write(
          DailyValidationsCompanion.custom(
            manuallyValidated: const Constant(false),
            updatedAt: Constant(now),
            version: _db.dailyValidations.version + const Constant(1),
          ),
        );
  }

  MealItem _toItem(MealItemRow row) => mealItemFromColumns(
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
