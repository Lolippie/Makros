import 'package:drift/native.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

import 'support/privacy.dart';

/// Un appareil : base locale, horloge contrôlée, repositories, moteur.
class Device {
  Device(this.remote, {required this.userId, required DateTime start})
    : now = start {
    db = MakrosDatabase(NativeDatabase.memory());
    meals = MealRepository(db, clock: () => now);
    measurements = MeasurementRepository(db, clock: () => now);
    profiles = ProfileRepository(db, clock: () => now);
    foods = FoodRepository(db, clock: () => now);
    engine = SyncEngine(db, remote, userId: userId, clock: () => now);
  }

  final InMemoryRemoteStore remote;
  final String userId;
  DateTime now;
  late final MakrosDatabase db;
  late final MealRepository meals;
  late final MeasurementRepository measurements;
  late final ProfileRepository profiles;
  late final FoodRepository foods;
  late final SyncEngine engine;

  void tick([Duration d = const Duration(minutes: 1)]) => now = now.add(d);
  Future<SyncReport> sync() => engine.sync();
}

void main() {
  const user = 'user-1';
  final day = DateTime.utc(2026, 12, 1);
  late InMemoryRemoteStore remote;
  late Device a;
  late Device b;

  const rice = Food(
    id: 'rice',
    name: 'Riz',
    macros: Macros(calories: 130, protein: 2.7, carbohydrates: 28, fat: 0.3),
  );

  Meal lunch(double grams, {String id = 'm1'}) => Meal(
    id: id,
    userId: user,
    date: day,
    type: MealType.lunch,
    items: [MealItem.fromFood(id: '$id-i', food: rice, quantity: grams)],
    createdAt: day,
    updatedAt: day,
  );

  setUp(() async {
    final schema = MakrosDatabase(NativeDatabase.memory());
    remote = InMemoryRemoteStore.forDatabase(schema)..currentUserId = user;
    schema.close();
    a = Device(remote, userId: user, start: DateTime.utc(2026, 12, 2, 8));
    b = Device(remote, userId: user, start: DateTime.utc(2026, 12, 2, 8));
    await acceptPrivacyPolicy(a.db, user);
    await acceptPrivacyPolicy(b.db, user);
  });
  tearDown(() async {
    await a.db.close();
    await b.db.close();
  });

  test('un repas saisi sur A apparaît sur B, avec ses ingrédients', () async {
    await a.meals.saveMeal(lunch(150));
    final pushed = await a.sync();
    expect(pushed.pushed, 3); // repas, ingrédient et accord (politique)

    final row = remote.rows('meals').single;
    expect(row['user_id'], user);
    expect(row['date'], '2026-12-01');
    expect(remote.rows('meal_items').single['user_id'], user);

    await b.sync();
    final onB = (await b.meals.mealsOn(user, day)).single;
    expect(onB.items.single.quantity, 150);
    expect(onB.items.single.foodName, 'Riz');
  });

  test('écriture validée en retard : rattrapée par la marge', () async {
    await a.meals.saveMeal(lunch(150));
    await a.sync();
    await b.sync();
    final cursor = DateTime.parse(
      remote.rows('meals').single['server_updated_at']! as String,
    );

    a.tick();
    await a.meals.saveMeal(lunch(200, id: 'm2'));
    await a.sync();
    // Écriture commencée avant la dernière lecture de B, validée après.
    remote
        .rows('meals')
        .firstWhere((r) => r['id'] == 'm2')['server_updated_at'] = cursor
        .subtract(const Duration(seconds: 30))
        .toIso8601String();

    await b.sync();
    expect((await b.meals.mealsOn(user, day)).map((m) => m.id), contains('m2'));
  });

  test('marge de relecture : lignes déjà reçues non recomptées', () async {
    await a.meals.saveMeal(lunch(150));
    await a.sync();
    expect((await b.sync()).pulled, greaterThan(0));
    await b.sync(); // reçoit ses propres envois
    final again = await b.sync();
    expect(again.pulled, 0);
    expect(again.pushed, 0);
  });

  test('dernière écriture gagnante, dans les deux sens', () async {
    await a.meals.saveMeal(lunch(100));
    await a.sync();
    await b.sync();

    b.tick(const Duration(minutes: 5));
    await b.meals.saveMeal(lunch(250)); // modification plus récente
    await b.sync();

    a.tick(const Duration(minutes: 2));
    await a.sync();
    expect(
      (await a.meals.mealsOn(user, day)).single.items.single.quantity,
      250,
    );
  });

  test('suppression logique propagée', () async {
    await a.meals.saveMeal(lunch(100));
    await a.sync();
    await b.sync();
    b.tick();
    await b.meals.deleteMeal('m1');
    await b.sync();
    a.tick();
    await a.sync();
    expect(await a.meals.mealsOn(user, day), isEmpty);
    expect(remote.rows('meals').single['deleted_at'], isNotNull);
  });

  test('booléens en bool côté serveur, en 0/1 en local', () async {
    await a.meals.setManualValidation(user, day, validated: true);
    await a.sync();
    expect(remote.rows('daily_validations').single['manually_validated'], true);
    await b.sync();
    expect(
      (await b.meals.manualValidation(user, day))!.manuallyValidated,
      true,
    );
  });

  test('cache Open Food Facts jamais poussé, aliment perso oui', () async {
    await a.foods.saveFood(rice, source: FoodSource.openFoodFacts);
    await a.foods.saveFood(
      const Food(
        id: 'perso',
        name: 'Galette maison',
        macros: Macros(calories: 200, protein: 8, carbohydrates: 30, fat: 5),
      ),
      userId: user,
    );
    await a.sync();
    expect(remote.rows('foods').map((r) => r['id']), ['perso']);
  });

  test(
    'marqueur « atteint » monotone malgré une édition plus récente',
    () async {
      final goal = UserGoal(
        id: 'g1',
        userId: user,
        type: GoalType.cut,
        targetWeight: 60,
        startDate: DateTime.utc(2026, 10, 1),
      );
      await a.profiles.createGoal(goal);
      await a.sync();
      await b.sync();

      // A pose le marqueur.
      a.tick();
      final onA = (await a.profiles.goals(user)).single;
      await a.profiles.updateGoal(
        onA.value.markAchieved(
          weight: true,
          achievedAt: DateTime.utc(2026, 12, 2),
        ),
        expectedVersion: onA.version,
      );
      // B, pas encore synchronisé, modifie l'ajustement calorique plus tard.
      b.tick(const Duration(minutes: 10));
      final onB = (await b.profiles.goals(user)).single;
      await b.profiles.updateGoal(
        onB.value.copyWith(
          calorieAdjustmentPercentage: const SetField<double?>(20),
        ),
        expectedVersion: onB.version,
      );

      await a.sync();
      await b.sync(); // B gagne (plus récent) mais garde le marqueur de A
      a.tick(const Duration(minutes: 20));
      await a.sync();

      for (final device in [a, b]) {
        final g = (await device.profiles.goals(user)).single.value;
        expect(g.targetWeightAchieved, isTrue, reason: 'marqueur perdu');
        expect(g.targetWeightAchievedAt, DateTime.utc(2026, 12, 2));
        expect(g.calorieAdjustmentPercentage, 20);
      }
    },
  );

  test('données hors connexion rattachées au compte puis envoyées', () async {
    const localId = 'local-device-uuid';
    await a.measurements.saveWeight(
      WeightHistory(
        id: 'w1',
        userId: localId,
        weight: 70,
        measuredAt: DateTime.utc(2026, 12, 1, 7),
      ),
    );
    await a.engine.adoptLocalData(localId);
    expect(await a.measurements.weights(localId), isEmpty);
    expect((await a.measurements.weights(user)).single.id, 'w1');
    await a.sync();
    expect(remote.rows('weight_entries').single['user_id'], user);
  });

  test('RLS simulée : impossible de pousser sans être connecté', () async {
    remote.currentUserId = null;
    await a.meals.saveMeal(lunch(100));
    await expectLater(a.sync(), throwsStateError);
  });

  test('sans accord sur la politique : rien n\'est envoyé', () async {
    final c = Device(remote, userId: user, start: DateTime.utc(2026, 12, 2, 8));
    addTearDown(c.db.close);
    await c.measurements.saveWeight(
      WeightHistory(
        id: 'w-c',
        userId: user,
        weight: 70,
        measuredAt: DateTime.utc(2026, 12, 2),
      ),
    );
    await expectLater(
      c.engine.sync(),
      throwsA(isA<PrivacyPolicyNotAcceptedException>()),
    );
    expect(remote.rows('weight_entries'), isEmpty);

    // Accord donné sur un autre appareil : reçu, puis l'envoi passe.
    await a.sync();
    await c.engine.sync();
    expect(remote.rows('weight_entries').single['id'], 'w-c');
  });

  WeekPlan week(String owner, String id, SportType sport) => WeekPlan(
    id: id,
    userId: owner,
    weekStart: DateTime.utc(2026, 11, 30),
    days: [
      PlannedActiveDay(
        id: '$id-d',
        weekPlanId: id,
        date: day,
        sessions: [
          PlannedSession(
            id: '$id-s',
            sportType: sport,
            intensity: ActivityIntensity.moderate,
            durationMinutes: 45,
          ),
        ],
      ),
    ],
    createdAt: day,
    updatedAt: day,
  );

  test('rattachement : le compte a déjà les mêmes données', () async {
    const localId = 'local';
    final settings = ExerciseSettingsRepository(a.db, clock: () => a.now);
    Future<void> rest(String owner, String exercise, int seconds) =>
        settings.save(
          ExerciseSettings(
            userId: owner,
            exercise: exercise,
            restSeconds: seconds,
          ),
        );
    final weeks = WeekPlanRepository(a.db, clock: () => a.now);
    await acceptPrivacyPolicy(a.db, localId);
    await rest(user, 'Squat', 100);
    await rest(localId, 'Dips', 60);
    await weeks.saveWeekPlan(week(user, 'compte', SportType.gym));
    a.tick();
    await rest(localId, 'Squat', 200);
    await rest(user, 'Dips', 90);
    await weeks.saveWeekPlan(week(localId, 'hors-ligne', SportType.running));

    await a.engine.adoptLocalData(localId);
    // Réglages : le plus récent. Semaine : celle du compte.
    expect((await settings.stored(user, 'Squat')).restSeconds, 200);
    expect((await settings.stored(user, 'Dips')).restSeconds, 90);
    expect((await weeks.weekOf(user, day))!.id, 'compte');
    expect(await a.db.select(a.db.plannedSessions).get(), hasLength(1));
    a.tick();
    await a.sync();
    expect(remote.rows('exercise_settings'), hasLength(2));
  });

  test('même semaine créée sur deux appareils : pas de blocage', () async {
    for (final (device, id) in [(a, 'wa'), (b, 'wb')]) {
      await WeekPlanRepository(
        device.db,
        clock: () => device.now,
      ).saveWeekPlan(week(user, id, SportType.gym));
    }
    await a.sync();
    await b.sync();
    a.tick();
    await a.sync();
    for (final device in [a, b]) {
      final stored = await WeekPlanRepository(device.db).weekOf(user, day);
      expect(stored!.id, 'wa');
      expect(stored.days.single.sessions.single.id, 'wa-s');
    }
    expect(remote.rows('week_plans'), hasLength(1));
  });

  test('même jour ajouté sur deux appareils : pas de blocage', () async {
    final weeksA = WeekPlanRepository(a.db, clock: () => a.now);
    final weeksB = WeekPlanRepository(b.db, clock: () => b.now);
    final base = week(user, 'w', SportType.gym);
    await weeksA.saveWeekPlan(base);
    await a.sync();
    await b.sync();
    WeekPlan withTuesday(String id) => WeekPlan(
      id: 'w',
      userId: user,
      weekStart: base.weekStart,
      days: [
        ...base.days,
        PlannedActiveDay(
          id: id,
          weekPlanId: 'w',
          date: day.add(const Duration(days: 1)),
          sessions: const [],
        ),
      ],
      createdAt: day,
      updatedAt: day,
    );
    a.tick();
    b.tick();
    await weeksA.saveWeekPlan(withTuesday('mardi-a'));
    await weeksB.saveWeekPlan(withTuesday('mardi-b'));
    await a.sync();
    await b.sync();
    expect((await weeksB.weekOf(user, day))!.days.last.id, 'mardi-a');
  });
}
