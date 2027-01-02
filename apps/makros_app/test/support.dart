import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:makros_app/src/account/account.dart';
import 'package:makros_app/src/account/auth_gateway.dart';
import 'package:makros_app/src/app/makros_app.dart';
import 'package:makros_app/src/data/app_storage.dart';
import 'package:makros_app/src/data/providers.dart';
import 'package:makros_core/makros_core.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';

const user = 'u1';
final now = DateTime.now().toUtc();
final today = civilDay(DateTime.now());

Food food(
  String name,
  double kcal,
  double carbs,
  double protein,
  double fat, {
  double? fiber = 1,
  double? sugars = 1,
}) => Food(
  id: name,
  name: name,
  macros: Macros(
    calories: kcal,
    carbohydrates: carbs,
    protein: protein,
    fat: fat,
    fiber: fiber,
  ),
  secondaryNutrients: SecondaryNutrients(
    sugars: sugars,
    saturatedFat: fat / 4,
    salt: .1,
  ),
);

final chicken = food('Poulet', 158, 0, 31, 3.6, fiber: 0, sugars: 0);
final rice = food('Riz cuit', 130, 28.5, 2.7, .3, sugars: .1);
final oats = food('Flocons d’avoine', 380, 58, 13, 7, fiber: 10);
final skyr = food('Skyr', 61, 4, 11, .2, fiber: 0, sugars: 4);
final apple = food('Pomme', 52, 12, .3, .2, fiber: null);

MealItem item(Food f, double quantity) =>
    MealItem.fromFood(id: newUuid(), food: f, quantity: quantity);

Recipe recipe(String id, String name, List<MealItem> items) => Recipe(
  id: id,
  userId: user,
  name: name,
  ingredients: items,
  createdAt: now,
  updatedAt: now,
);

/// Démarre l'app sur un téléphone de 390 x 844, base en mémoire.
Future<MakrosDatabase> startApp(
  WidgetTester tester, {
  bool filled = true,
  double textScale = 1,
  Size size = const Size(390, 844),
  OwnerStatus status = OwnerStatus.local,
  AuthGateway Function(MakrosDatabase db)? auth,
  bool emailSignIn = true,
  void Function(Owner owner)? onOwner,
  List<Override> overrides = const [],
  Future<void> Function(MakrosDatabase db)? seed,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final db = MakrosDatabase(NativeDatabase.memory());
  await db.customSelect('SELECT 1').get();
  if (filled) await _fill(db);
  if (seed != null) await seed(db);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageProvider.overrideWithValue(
          AppStorage(
            database: db,
            owner: Owner(user, status),
            saveOwner: (owner) async => onOwner?.call(owner),
          ),
        ),
        authGatewayProvider.overrideWithValue(auth?.call(db)),
        emailSignInProvider.overrideWithValue(emailSignIn),
        ...overrides,
      ],
      child: const MakrosApp(),
    ),
  );
  await tester.pumpAndSettle();
  // Démonte l'app puis ferme la base, sinon des minuteurs restent en attente.
  addTearDown(db.close);
  return db;
}

Future<void> _fill(MakrosDatabase db) async {
  for (final f in [chicken, rice, oats, skyr, apple]) {
    await FoodRepository(db).saveFood(f, userId: user);
  }
  await FavoriteRepository(db)
      .addFood(FavoriteFood.fromFood(userId: user, food: skyr, now: now));
  final recipes = RecipeRepository(db);
  await recipes.saveRecipe(
    recipe('r1', 'Poulet riz', [item(chicken, 130), item(rice, 200)]),
  );
  await recipes.saveRecipe(recipe('r2', 'Porridge', [item(oats, 60)]));
  final meals = MealRepository(db);
  await meals.saveMeal(
    Meal(
      id: 'm1',
      userId: user,
      date: today,
      type: MealType.lunch,
      recipeId: 'r1',
      name: 'Poulet riz',
      items: [item(chicken, 130), item(rice, 200)],
      createdAt: now,
      updatedAt: now,
    ),
  );
  await meals.saveMeal(
    Meal(
      id: 'm2',
      userId: user,
      date: today,
      type: MealType.snack,
      items: [item(skyr, 200), item(apple, 150)],
      createdAt: now,
      updatedAt: now,
    ),
  );
  await DailyTargetRepository(db).saveSnapshots([
    DailyTargetSnapshot(
      userId: user,
      date: today,
      target: const Macros(
        calories: 2150,
        protein: 140,
        carbohydrates: 240,
        fat: 70,
        fiber: 30,
      ),
      feasibility: TargetFeasibility.valid,
      caloriesKcal: 2150,
      referenceCaloriesKcal: 2150,
      exerciseCaloriesKcal: 0,
      calculationVersion: 'test',
      computedAt: now,
    ),
  ], today: today);
  await MeasurementRepository(db).saveWeight(
    WeightHistory(id: 'w1', userId: user, weight: 70, measuredAt: now),
  );
}
