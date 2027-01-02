import 'package:drift/drift.dart';
import 'package:makros_models/models.dart';

import '../database/makros_database.dart';
import 'repository_support.dart';

/// Origine d'une fiche aliment.
enum FoodSource { manual, openFoodFacts }

/// Aliments personnels (userId renseigné) et cache local d'Open Food Facts
/// (userId null). Corriger une fiche ne modifie jamais les repas passés,
/// qui portent une copie figée des valeurs.
class FoodRepository {
  FoodRepository(this._db, {Clock clock = systemClock}) : _clock = clock;

  final MakrosDatabase _db;
  final Clock _clock;

  Future<void> saveFood(
    Food food, {
    String? userId,
    FoodSource source = FoodSource.manual,
  }) => _db.transaction(() async {
    final m = food.macros;
    final values = [
      m.calories,
      m.protein,
      m.carbohydrates,
      m.fat,
      if (m.fiber != null) m.fiber!,
    ];
    if (food.name.trim().isEmpty ||
        values.any((v) => !v.isFinite || v < 0) ||
        (food.servingSize != null &&
            (!food.servingSize!.isFinite || food.servingSize! <= 0))) {
      throw ArgumentError('Fiche aliment invalide : ${food.id}.');
    }
    final now = _clock();
    final existing = await (_db.select(
      _db.foods,
    )..where((f) => f.id.equals(food.id))).getSingleOrNull();
    await _db
        .into(_db.foods)
        .insertOnConflictUpdate(
          FoodsCompanion.insert(
            id: food.id,
            userId: Value(userId),
            name: food.name.trim(),
            barcode: Value(food.barcode),
            imageUrl: Value(food.imageUrl),
            nutritionBasis: food.nutritionBasis,
            servingSize: Value(food.servingSize),
            foodCategory: Value(food.foodCategory),
            source: Value(source.name),
            calories: m.calories,
            protein: m.protein,
            carbohydrates: m.carbohydrates,
            fat: m.fat,
            fiber: Value(m.fiber),
            sugars: Value(food.secondaryNutrients?.sugars),
            saturatedFat: Value(food.secondaryNutrients?.saturatedFat),
            salt: Value(food.secondaryNutrients?.salt),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            deletedAt: const Value(null),
            version: Value((existing?.version ?? 0) + 1),
          ),
        );
  });

  /// Corrige une fiche sans changer son propriétaire ni son origine. Une
  /// fiche connue seulement par sa copie en favori rejoint le cache du
  /// téléphone.
  Future<void> updateFood(Food food) async {
    final row = await (_db.select(
      _db.foods,
    )..where((f) => f.id.equals(food.id))).getSingleOrNull();
    await saveFood(
      food,
      userId: row?.userId,
      source: row == null
          ? FoodSource.openFoodFacts
          : FoodSource.values.byName(row.source),
    );
  }

  /// Recherche par nom (insensible à la casse) parmi les aliments de
  /// l'utilisateur et le cache partagé.
  Future<List<Food>> search(
    String userId,
    String query, {
    int limit = 30,
  }) async {
    final text = query.trim();
    if (text.isEmpty) return const [];
    final pattern = '%${text.replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
    final rows =
        await (_db.select(_db.foods)
              ..where(
                (f) =>
                    f.deletedAt.isNull() &
                    (f.userId.equals(userId) | f.userId.isNull()) &
                    f.name.like(pattern, escapeChar: r'\'),
              )
              ..orderBy([
                (f) => OrderingTerm(expression: f.name.collate(Collate.noCase)),
              ])
              ..limit(limit))
            .get();
    return rows.map(_toFood).toList(growable: false);
  }

  /// Tous les aliments de l'utilisateur et du cache partagé, par nom.
  Future<List<Food>> foods(String userId) async {
    final rows =
        await (_db.select(_db.foods)
              ..where(
                (f) =>
                    f.deletedAt.isNull() &
                    (f.userId.equals(userId) | f.userId.isNull()),
              )
              ..orderBy([
                (f) => OrderingTerm(expression: f.name.collate(Collate.noCase)),
              ]))
            .get();
    return rows.map(_toFood).toList(growable: false);
  }

  Future<Food?> byBarcode(String userId, String barcode) async {
    final rows =
        await (_db.select(_db.foods)..where(
              (f) =>
                  f.deletedAt.isNull() &
                  f.barcode.equals(barcode) &
                  (f.userId.equals(userId) | f.userId.isNull()),
            ))
            .get();
    if (rows.isEmpty) return null;
    // Une fiche personnelle prime sur le cache Open Food Facts.
    rows.sort(
      (a, b) => (a.userId == null ? 1 : 0) - (b.userId == null ? 1 : 0),
    );
    return _toFood(rows.first);
  }

  Future<void> deleteFood(String id) async {
    final now = _clock();
    await (_db.update(
      _db.foods,
    )..where((f) => f.id.equals(id) & f.deletedAt.isNull())).write(
      FoodsCompanion.custom(
        deletedAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.foods.version + const Constant(1),
      ),
    );
  }

  /// Annule [deleteFood] sans changer l'origine de la fiche.
  Future<void> restoreFood(String id) async {
    await (_db.update(
      _db.foods,
    )..where((f) => f.id.equals(id) & f.deletedAt.isNotNull())).write(
      FoodsCompanion.custom(
        deletedAt: const Constant(null),
        updatedAt: Constant(_clock()),
        version: _db.foods.version + const Constant(1),
      ),
    );
  }

  Food _toFood(FoodRow row) => Food(
    id: row.id,
    name: row.name,
    barcode: row.barcode,
    imageUrl: row.imageUrl,
    nutritionBasis: row.nutritionBasis,
    servingSize: row.servingSize,
    foodCategory: row.foodCategory,
    macros: Macros(
      calories: row.calories,
      protein: row.protein,
      carbohydrates: row.carbohydrates,
      fat: row.fat,
      fiber: row.fiber,
    ),
    secondaryNutrients:
        row.sugars == null && row.saturatedFat == null && row.salt == null
        ? null
        : SecondaryNutrients(
            sugars: row.sugars,
            saturatedFat: row.saturatedFat,
            salt: row.salt,
          ),
  );
}
