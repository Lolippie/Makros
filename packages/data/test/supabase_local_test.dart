/// Aller-retour contre un vrai Supabase **local et jetable** (jamais le
/// projet en ligne : des comptes y sont créés). Ignoré sans configuration.
/// Mode d'emploi : docs/SUPABASE.md.
library;

import 'dart:io';

import 'package:drift/native.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:supabase/supabase.dart';
import 'package:test/test.dart';

import 'support/privacy.dart';

final _url = Platform.environment['SUPABASE_LOCAL_URL'];
final _key = Platform.environment['SUPABASE_LOCAL_KEY'];

const _skyr = Food(
  id: 'skyr',
  name: 'Skyr',
  macros: Macros(calories: 60, protein: 11, carbohydrates: 4, fat: 0.2),
);

void main() {
  if (_url == null || _key == null) {
    test('Supabase local', () {}, skip: 'SUPABASE_LOCAL_URL/KEY absents');
    return;
  }
  if (!{'127.0.0.1', 'localhost'}.contains(Uri.parse(_url!).host)) {
    throw StateError('Test réservé à un Supabase local.');
  }

  final run = DateTime.now().microsecondsSinceEpoch;
  final now = DateTime.utc(2026, 12, 30, 10, 0, 0, 123, 456);
  final day = DateTime.utc(2026, 12, 30);
  var accounts = 0;

  Future<SupabaseClient> account() async {
    final client = SupabaseClient(
      _url!,
      _key!,
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    );
    addTearDown(client.dispose);
    await client.auth.signUp(
      email: 'test-$run-${accounts++}@example.com',
      password: 'mot-de-passe-local',
    );
    return client;
  }

  MakrosDatabase device() {
    final db = MakrosDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    return db;
  }

  SyncEngine engine(MakrosDatabase db, SupabaseClient client) => SyncEngine(
    db,
    SupabaseRemoteStore.forDatabase(client, db),
    userId: client.auth.currentUser!.id,
  );

  Future<List<Map<String, Object?>>> rows(
    MakrosDatabase db,
    String table,
  ) async => [
    for (final row
        in await db.customSelect('SELECT * FROM $table ORDER BY 1, 2').get())
      {
        for (final MapEntry(:key, :value) in row.data.entries)
          key: key.endsWith('_at') && value is String && value.contains('T')
              ? DateTime.parse(value).toUtc()
              : value,
      },
  ];

  MealItem item(String id) =>
      MealItem.fromFood(id: '$id-$run', food: _skyr, quantity: 150);

  WeekPlan week(String user, String id) => WeekPlan(
    id: '$id-$run',
    userId: user,
    weekStart: DateTime.utc(2026, 12, 28),
    days: [
      PlannedActiveDay(
        id: '$id-j-$run',
        weekPlanId: '$id-$run',
        date: day,
        sessions: [
          PlannedSession(
            id: '$id-s-$run',
            sportType: SportType.gym,
            intensity: ActivityIntensity.moderate,
            durationMinutes: 60,
          ),
        ],
      ),
    ],
    createdAt: now,
    updatedAt: now,
  );

  Workout workout(String user, List<String> sets) => Workout(
    id: 'w-$run',
    userId: user,
    date: day,
    sets: [
      for (final id in sets)
        WorkoutSet(
          id: '$id-$run',
          workoutId: 'w-$run',
          exercise: 'Élévations latérales',
          reps: 12,
          weightKg: 7.5,
          rpe: 8.5,
        ),
    ],
    createdAt: now,
    updatedAt: now,
  );

  Future<void> seed(MakrosDatabase db, String user) async {
    DateTime clock() => now;
    await acceptPrivacyPolicy(db, user);
    final profiles = ProfileRepository(db, clock: clock);
    await profiles.saveProfile(
      UserProfile(
        userId: user,
        birthDate: DateTime.utc(1995, 5, 10),
        height: 170,
        gender: Gender.female,
        activityLevel: ActivityLevel.lightlyActive,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await profiles.createGoal(
      UserGoal(
        id: 'g-$run',
        userId: user,
        type: GoalType.cut,
        targetWeight: 60,
        startDate: DateTime.utc(2026, 10, 1),
      ),
    );
    await TransitionRepository(db, clock: clock).saveTransition(
      NutritionTransition(
        id: 't-$run',
        userGoalId: 'g-$run',
        startingCalories: 1800,
        targetCalories: 2200,
        stepCalories: 100,
        stepDurationDays: 7,
        startDate: day,
      ),
    );
    final measurements = MeasurementRepository(db, clock: clock);
    await measurements.saveWeight(
      WeightHistory(id: 'p-$run', userId: user, weight: 65.4, measuredAt: now),
    );
    await measurements.saveBodyFat(
      BodyFatHistory(
        id: 'bf-$run',
        userId: user,
        bodyFatPercentage: 24.5,
        measuredAt: now,
      ),
    );
    await measurements.saveMuscleMass(
      MuscleMassHistory(
        id: 'mm-$run',
        userId: user,
        value: 31.2,
        unit: MuscleMassUnit.kilogram,
        measuredAt: now,
      ),
    );
    await measurements.saveBodyMeasurement(
      BodyMeasurement(
        id: 'bm-$run',
        userId: user,
        type: BodyMeasurementType.waist,
        centimeters: 71.5,
        measuredAt: now,
      ),
    );
    await FoodRepository(db, clock: clock).saveFood(
      Food(id: 'f-$run', name: 'Crème brûlée', macros: _skyr.macros),
      userId: user,
    );
    final meals = MealRepository(db, clock: clock);
    await meals.saveMeal(
      Meal(
        id: 'm-$run',
        userId: user,
        date: day,
        type: MealType.lunch,
        items: [item('mi')],
        createdAt: now,
        updatedAt: now,
      ),
    );
    await meals.setManualValidation(
      user,
      DateTime.utc(2026, 12, 29),
      validated: true,
    );
    await RecipeRepository(db, clock: clock).saveRecipe(
      Recipe(
        id: 'r-$run',
        userId: user,
        name: 'Bol',
        ingredients: [item('ri')],
        steps: [RecipeStep(id: 'rs-$run', description: 'Mélanger', order: 0)],
        createdAt: now,
        updatedAt: now,
      ),
    );
    await WeekPlanRepository(db, clock: clock).saveWeekPlan(week(user, 'wp'));
    await DailyTargetRepository(db, clock: clock).saveSnapshots([
      DailyTargetSnapshot(
        userId: user,
        date: day,
        target: const Macros(
          calories: 2000,
          protein: 130,
          carbohydrates: 220,
          fat: 60,
        ),
        feasibility: TargetFeasibility.valid,
        caloriesKcal: 2000,
        referenceCaloriesKcal: 1900,
        exerciseCaloriesKcal: 300,
        calculationVersion: 'test',
        computedAt: now,
        weightKg: 65.4,
      ),
    ], today: day);
    await PlannedMealRepository(db, clock: clock).savePlan(
      PlannedMeal(
        id: 'pm-$run',
        userId: user,
        date: day,
        type: MealType.breakfast,
        items: [item('pmi')],
        createdAt: now,
        updatedAt: now,
      ),
    );
    await PantryRepository(db, clock: clock).setItem(
      PantryItem.fromFood(
        userId: user,
        food: _skyr,
        availableQuantity: 500,
        now: now,
      ),
    );
    await PreferencesRepository(db, clock: clock).save(
      MealPreferences(
        userId: user,
        diet: Diet.vegetarian,
        allergies: const ['Arachide', 'Lactose'],
        createdAt: now,
        updatedAt: now,
      ),
    );
    await ShoppingRepository(db, clock: clock).saveList(
      ShoppingList(
        id: 'l-$run',
        userId: user,
        name: 'Semaine 1',
        fromDate: day,
        toDate: day,
        items: [
          ShoppingItem(
            id: 'li-$run',
            shoppingListId: 'l-$run',
            name: 'Sel',
            createdAt: now,
            updatedAt: now,
          ),
        ],
        createdAt: now,
        updatedAt: now,
      ),
    );
    final favorites = FavoriteRepository(db, clock: clock);
    await favorites.addFood(
      FavoriteFood.fromFood(userId: user, food: _skyr, now: now),
    );
    await favorites.addRecipe(user, 'r-$run');
    await WorkoutRepository(
      db,
      clock: clock,
    ).saveWorkout(workout(user, ['s1', 's2']));
    final settings = ExerciseSettingsRepository(db, clock: clock);
    await settings.save(ExerciseSettings(userId: user, restSeconds: 90));
    await settings.rename(user, 'Lateral raise', 'Élévations latérales');
  }

  test('toutes les tables : envoyées, reçues à l’identique, isolées', () async {
    final client = await account();
    final user = client.auth.currentUser!.id;
    final a = device();
    final b = device();
    await seed(a, user);
    await engine(a, client).sync();
    await engine(b, client).sync();
    for (final table in a.syncedTables) {
      final name = table.actualTableName;
      final sent = await rows(a, name);
      expect(sent, isNotEmpty, reason: '$name non couverte par ce test');
      expect(await rows(b, name), sent, reason: name);
    }

    // Suppression faite sur B, reçue par A.
    await WorkoutRepository(b).saveWorkout(workout(user, ['s2']));
    await engine(b, client).sync();
    await engine(a, client).sync();
    final sets = (await WorkoutRepository(a).workout(user, 'w-$run'))!.sets;
    expect(sets.single.id, 's2-$run');

    // Un autre compte ne reçoit rien.
    final other = await account();
    final c = device();
    await acceptPrivacyPolicy(c, other.auth.currentUser!.id);
    expect((await engine(c, other).sync()).pulled, 0);
  });

  test('hors connexion puis compte existant, semaine déjà planifiée', () async {
    final client = await account();
    final user = client.auth.currentUser!.id;
    final a = device();
    await acceptPrivacyPolicy(a, user);
    await WeekPlanRepository(a).saveWeekPlan(week(user, 'compte'));
    await engine(a, client).sync();

    final b = device();
    await acceptPrivacyPolicy(b, 'local');
    await WeekPlanRepository(b).saveWeekPlan(week('local', 'local'));
    final sync = engine(b, client);
    await sync.adoptLocalData('local');
    await sync.sync();
    final stored = await WeekPlanRepository(b).weekOf(user, day);
    expect(stored!.id, 'compte-$run');
    expect(stored.days.single.sessions, hasLength(1));
  });
}
