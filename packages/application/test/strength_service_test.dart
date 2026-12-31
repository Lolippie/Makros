import 'package:drift/native.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  const user = 'u1';
  final today = DateTime.utc(2026, 12, 20); // dimanche
  late MakrosDatabase db;
  late WeekPlanRepository weeks;
  late ProfileRepository profiles;
  late ExerciseSettingsRepository settings;
  late StrengthService service;
  var n = 0;

  setUp(() async {
    db = MakrosDatabase(NativeDatabase.memory());
    weeks = WeekPlanRepository(db, clock: () => today);
    profiles = ProfileRepository(db, clock: () => today);
    service = StrengthService(
      workouts: WorkoutRepository(db, clock: () => today),
      weeks: weeks,
      profiles: profiles,
      settings: settings = ExerciseSettingsRepository(db, clock: () => today),
    );
    await weeks.saveWeekPlan(
      WeekPlan(
        id: 'wp',
        userId: user,
        weekStart: DateTime.utc(2026, 12, 14),
        days: [
          PlannedActiveDay(
            id: 'd1',
            weekPlanId: 'wp',
            date: DateTime.utc(2026, 12, 16),
            sessions: const [
              PlannedSession(
                id: 'gym',
                sportType: SportType.gym,
                intensity: ActivityIntensity.moderate,
                durationMinutes: 60,
              ),
            ],
          ),
        ],
        createdAt: today,
        updatedAt: today,
      ),
    );
  });
  tearDown(() => db.close());

  Workout workout(DateTime date, double kg, {String? planned}) {
    final id = 'w${n++}';
    return Workout(
      id: id,
      userId: user,
      date: date,
      plannedSessionId: planned,
      sets: [
        WorkoutSet(
          id: 's${n++}',
          workoutId: id,
          exercise: 'Squat',
          reps: 5,
          weightKg: kg,
        ),
      ],
      createdAt: today,
      updatedAt: today,
    );
  }

  test('séance rattachée à la séance prévue du jour, ou seule', () async {
    await service.logWorkout(
      workout(DateTime.utc(2026, 12, 16), 100, planned: 'gym'),
    );
    await service.logWorkout(workout(DateTime.utc(2026, 12, 18), 102.5));
    await expectLater(
      service.logWorkout(
        workout(DateTime.utc(2026, 12, 17), 100, planned: 'gym'),
      ),
      throwsArgumentError,
    );
    final p = (await service.progress(user, today: today)).single;
    expect(p.best.weightKg, 102.5);
    expect(p.sessions, 2);
  });

  test('constat de stagnation, précisé en sèche', () async {
    await profiles.createGoal(
      UserGoal(
        id: 'g1',
        userId: user,
        type: GoalType.cut,
        startDate: DateTime.utc(2026, 10, 1),
      ),
    );
    for (final (daysAgo, kg) in [(30, 100.0), (15, 97.5), (8, 100.0)]) {
      await service.logWorkout(
        workout(today.subtract(Duration(days: daysAgo)), kg),
      );
    }
    expect(await service.stalls(user, today: today), isEmpty);
    await service.logWorkout(
      workout(today.subtract(const Duration(days: 1)), 100),
    );
    final stall = (await service.stalls(user, today: today)).single;
    expect(stall.exercise, 'Squat');
    expect(stall.duringCut, isTrue);
  });

  test('ancienne séance modifiable après un changement de planning', () async {
    final w = workout(DateTime.utc(2026, 12, 16), 100, planned: 'gym');
    await service.logWorkout(w);
    // Planning remplacé : la séance prévue « gym » disparaît.
    await weeks.saveWeekPlan(
      WeekPlan(
        id: 'wp',
        userId: user,
        weekStart: DateTime.utc(2026, 12, 14),
        createdAt: today,
        updatedAt: today,
      ),
    );
    await service.logWorkout(
      Workout(
        id: w.id,
        userId: user,
        date: w.date,
        plannedSessionId: 'gym',
        notes: 'Bonne séance',
        sets: w.sets,
        createdAt: today,
        updatedAt: today,
      ),
    );
    // Changer de jour revérifie le rattachement.
    await expectLater(
      service.logWorkout(
        Workout(
          id: w.id,
          userId: user,
          date: DateTime.utc(2026, 12, 17),
          plannedSessionId: 'gym',
          sets: const [],
          createdAt: today,
          updatedAt: today,
        ),
      ),
      throwsArgumentError,
    );
  });

  test('saisie série par série : séance enregistrée, repos réglé', () async {
    await settings.save(
      ExerciseSettings(userId: user, exercise: 'Squat', restSeconds: 180),
    );
    WorkoutSet set(String id, int reps, double kg) => WorkoutSet(
      id: id,
      workoutId: 'live',
      exercise: 'squat',
      reps: reps,
      weightKg: kg,
    );
    final first = await service.logSet(
      user,
      set('a', 8, 60),
      date: today,
      now: today,
      name: 'Jambes',
    );
    expect(first.rest.remaining(today), const Duration(minutes: 3));
    await service.logSet(user, set('b', 7, 60), date: today, now: today);
    // Même identifiant : correction, pas une série de plus.
    await service.logSet(user, set('a', 9, 60), date: today, now: today);
    final stored = await service.workouts.workout(user, 'live');
    expect(stored!.sets.map((s) => (s.id, s.reps)), [('a', 9), ('b', 7)]);
    expect(stored.name, 'Jambes');
  });

  test('retirer une série, puis la dernière : séance supprimée', () async {
    final w = workout(today, 100);
    await service.logWorkout(w);
    await service.logSet(
      user,
      WorkoutSet(
        id: 'x',
        workoutId: w.id,
        exercise: 'Squat',
        reps: 3,
        weightKg: 110,
      ),
      date: today,
      now: today,
    );
    await service.removeSet(user, w.id, 'x');
    expect((await service.workouts.workout(user, w.id))!.sets, hasLength(1));
    await service.removeSet(user, w.id, w.sets.single.id);
    expect(await service.workouts.workouts(user), isEmpty);
  });

  test('repères et courbe suivent les réglages de l’exercice', () async {
    expect(await service.overview(user, 'Squat', today: today), isNull);
    for (final (daysAgo, kg) in [(40, 120.0), (10, 100.0), (2, 95.0)]) {
      await service.logWorkout(
        workout(today.subtract(Duration(days: daysAgo)), kg),
      );
    }
    var o = (await service.overview(user, 'squat', today: today))!;
    expect(o.lastSets.single.weightKg, 95);
    expect((o.heaviest!.weightKg, o.heaviest!.reps), (100.0, 5));
    await settings.save(ExerciseSettings(userId: user, bestPeriodDays: 60));
    await settings.save(
      ExerciseSettings(
        userId: user,
        exercise: 'Squat',
        metric: StrengthMetric.volume,
      ),
    );
    o = (await service.overview(user, 'squat', today: today))!;
    expect(o.heaviest!.weightKg, 120);
    final curve = await service.curve(user, 'squat', today: today);
    expect(curve.points.map((p) => p.value), [600, 500, 475]);
    final recent = await service.curve(
      user,
      'squat',
      today: today,
      from: today.subtract(const Duration(days: 10)),
      metric: StrengthMetric.weight,
    );
    expect(recent.points.map((p) => p.value), [100, 95]);
  });

  WorkoutSet quick(String id, String exercise, double kg) => WorkoutSet(
    id: id,
    workoutId: 'live',
    exercise: exercise,
    reps: 5,
    weightKg: kg,
  );

  test(
    'séries enregistrées ou retirées en même temps : rien de perdu',
    () async {
      await Future.wait([
        for (final id in ['a', 'b', 'c'])
          service.logSet(user, quick(id, 'Squat', 50), date: today, now: today),
      ]);
      await Future.wait([
        service.logSet(user, quick('d', 'Squat', 60), date: today, now: today),
        service.removeSet(user, 'live', 'a'),
      ]);
      final stored = await service.workouts.workout(user, 'live');
      expect(stored!.sets.map((s) => s.id), ['b', 'c', 'd']);
    },
  );

  test('fusion de deux exercices : historique et réglages réunis', () async {
    for (final set in [
      quick('a', 'Élévations', 10),
      quick('b', 'ÉLÉVATIONS', 12),
      quick('c', 'Latérales', 8),
    ]) {
      await service.logSet(user, set, date: today, now: today);
    }
    await settings.save(
      ExerciseSettings(
        userId: user,
        exercise: 'Élévations',
        restSeconds: 60,
        bestPeriodDays: 90,
      ),
    );
    await settings.save(
      ExerciseSettings(userId: user, exercise: 'Latérales', restSeconds: 75),
    );
    expect(await service.renameExercise(user, 'élévations', '  Latérales '), 2);
    expect((await service.progress(user, today: today)), hasLength(1));
    final merged = await settings.stored(user, 'Latérales');
    expect((merged.restSeconds, merged.bestPeriodDays), (75, 90));
    expect((await settings.stored(user, 'Élévations')).restSeconds, isNull);
    await expectLater(
      () => service.renameExercise(user, 'Latérales', ' '),
      throwsArgumentError,
    );
  });
}
