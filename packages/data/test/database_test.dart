import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  late MakrosDatabase db;
  final now = DateTime.utc(2026, 12, 2, 10);

  setUp(() => db = MakrosDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('schéma créé : toutes les tables existent', () async {
    final rows = await db
        .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
        .get();
    final names = rows.map((r) => r.read<String>('name')).toSet();
    expect(
      names,
      containsAll([
        'user_profiles',
        'user_goals',
        'nutrition_transitions',
        'weight_entries',
        'body_fat_entries',
        'muscle_mass_entries',
        'foods',
        'meals',
        'meal_items',
        'recipes',
        'recipe_ingredients',
        'recipe_steps',
        'week_plans',
        'planned_days',
        'planned_sessions',
        'daily_validations',
      ]),
    );
  });

  test('jour civil stocké en texte AAAA-MM-JJ, enum par son nom', () async {
    await db
        .into(db.meals)
        .insert(
          MealsCompanion.insert(
            id: 'm1',
            userId: 'u1',
            date: DateTime(2026, 3, 29, 23, 30),
            type: MealType.dinner,
            createdAt: now,
            updatedAt: now,
          ),
        );
    final raw = await db
        .customSelect('SELECT date, type, version FROM meals')
        .getSingle();
    expect(raw.read<String>('date'), '2026-03-29');
    expect(raw.read<String>('type'), 'dinner');
    expect(raw.read<int>('version'), 1);

    final row = await db.select(db.meals).getSingle();
    expect(row.date, DateTime.utc(2026, 3, 29));
    expect(row.deletedAt, isNull);
  });

  test('clés étrangères actives : ingrédient sans repas refusé', () async {
    await expectLater(
      db
          .into(db.mealItems)
          .insert(
            MealItemsCompanion.insert(
              id: 'i1',
              mealId: 'absent',
              foodId: 'f',
              foodName: 'x',
              nutritionBasis: NutritionBasis.per100g,
              calories: 1,
              protein: 1,
              carbohydrates: 1,
              fat: 1,
              quantity: 100,
              unit: QuantityUnit.gram,
              position: 0,
              createdAt: now,
              updatedAt: now,
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });

  test('une seule semaine planifiée par utilisateur et lundi', () async {
    WeekPlansCompanion week(String id) => WeekPlansCompanion.insert(
      id: id,
      userId: 'u1',
      weekStart: DateTime.utc(2026, 11, 2),
      createdAt: now,
      updatedAt: now,
    );
    await db.into(db.weekPlans).insert(week('w1'));
    await expectLater(
      db.into(db.weekPlans).insert(week('w2')),
      throwsA(isA<SqliteException>()),
    );
  });

  test('fibres inconnues stockées null, jamais 0', () async {
    await db
        .into(db.foods)
        .insert(
          FoodsCompanion.insert(
            id: 'f1',
            name: 'Produit OFF',
            nutritionBasis: NutritionBasis.per100g,
            calories: 100,
            protein: 5,
            carbohydrates: 10,
            fat: 3,
            createdAt: now,
            updatedAt: now,
          ),
        );
    final food = await db.select(db.foods).getSingle();
    expect(food.fiber, isNull);
    expect(food.source, 'manual');
    expect(food.userId, isNull);
  });

  test('horodatage relu en UTC (pas de glissement de jour civil)', () async {
    final lateEvening = DateTime.utc(2026, 12, 1, 23, 30);
    await db
        .into(db.weightEntries)
        .insert(
          WeightEntriesCompanion.insert(
            id: 'w1',
            userId: 'u1',
            weightKg: 70,
            measuredAt: lateEvening,
            createdAt: now,
            updatedAt: now,
          ),
        );
    final row = await db.select(db.weightEntries).getSingle();
    expect(row.measuredAt, lateEvening);
    expect(row.measuredAt.isUtc, isTrue);
  });

  test('formatCivilDay', () {
    expect(formatCivilDay(DateTime(2026, 1, 5, 23, 59)), '2026-01-05');
    expect(
      Value(formatCivilDay(DateTime.utc(999, 12, 31))).value,
      '0999-12-31',
    );
  });
}
