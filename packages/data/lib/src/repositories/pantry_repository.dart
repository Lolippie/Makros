import 'package:drift/drift.dart';
import 'package:makros_models/models.dart';

import '../database/makros_database.dart';
import 'repository_support.dart';

/// Garde-manger : un aliment au plus par utilisateur, quantité facultative
/// jamais décomptée automatiquement.
class PantryRepository {
  PantryRepository(this._db, {Clock clock = systemClock}) : _clock = clock;

  final MakrosDatabase _db;
  final Clock _clock;

  /// Ajoute l'aliment ou met à jour sa quantité et ses valeurs. Un aliment
  /// retiré puis rajouté réutilise sa ligne.
  Future<void> setItem(PantryItem item) => _db.transaction(() async {
    final now = _clock();
    final existing = await _row(item.userId, item.foodId);
    final m = item.macrosPer100;
    await _db
        .into(_db.pantryItems)
        .insertOnConflictUpdate(
          PantryItemsCompanion.insert(
            userId: item.userId,
            foodId: item.foodId,
            foodName: item.foodName,
            nutritionBasis: item.nutritionBasis,
            calories: m.calories,
            protein: m.protein,
            carbohydrates: m.carbohydrates,
            fat: m.fat,
            fiber: Value(m.fiber),
            servingSize: Value(item.servingSize),
            unit: item.unit,
            availableQuantity: Value(item.availableQuantity),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            deletedAt: const Value(null),
            version: Value((existing?.version ?? 0) + 1),
          ),
        );
  });

  /// Contenu du garde-manger, par nom d'aliment.
  Future<List<PantryItem>> items(String userId) async {
    final rows =
        await (_db.select(_db.pantryItems)
              ..where((p) => p.userId.equals(userId) & p.deletedAt.isNull())
              ..orderBy([
                (p) => OrderingTerm(
                  expression: p.foodName.collate(Collate.noCase),
                ),
              ]))
            .get();
    return [for (final row in rows) _toItem(row)];
  }

  Future<PantryItem?> item(String userId, String foodId) async {
    final row = await _row(userId, foodId);
    return row == null || row.deletedAt != null ? null : _toItem(row);
  }

  /// Retire l'aliment (suppression logique, propagée à la synchronisation).
  Future<void> removeItem(String userId, String foodId) async {
    final now = _clock();
    await (_db.update(_db.pantryItems)..where(
          (p) =>
              p.userId.equals(userId) &
              p.foodId.equals(foodId) &
              p.deletedAt.isNull(),
        ))
        .write(
          PantryItemsCompanion.custom(
            deletedAt: Constant(now),
            updatedAt: Constant(now),
            version: _db.pantryItems.version + const Constant(1),
          ),
        );
  }

  Future<PantryItemRow?> _row(String userId, String foodId) =>
      (_db.select(_db.pantryItems)
            ..where((p) => p.userId.equals(userId) & p.foodId.equals(foodId)))
          .getSingleOrNull();

  static PantryItem _toItem(PantryItemRow row) => PantryItem(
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
    unit: row.unit,
    availableQuantity: row.availableQuantity,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
  );
}
