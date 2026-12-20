import 'package:drift/native.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 20, 18);
  late MakrosDatabase db;
  late WorkoutRepository repo;

  setUp(() {
    db = MakrosDatabase(NativeDatabase.memory());
    repo = WorkoutRepository(db, clock: () => now);
  });
  tearDown(() => db.close());

  Workout workout(String id, DateTime date, List<WorkoutSet> sets) => Workout(
    id: id,
    userId: 'u1',
    date: date,
    plannedSessionId: 's1',
    name: 'Haut du corps',
    sets: sets,
    createdAt: now,
    updatedAt: now,
  );

  WorkoutSet set(String id, String workoutId, int reps, double kg) =>
      WorkoutSet(
        id: id,
        workoutId: workoutId,
        exercise: '  Développé   couché ',
        reps: reps,
        weightKg: kg,
        rpe: 8,
      );

  test('séance : aller-retour, ordre des séries, remplacement', () async {
    await repo.saveWorkout(
      workout('w1', DateTime.utc(2026, 12, 18), [
        set('a', 'w1', 8, 60),
        set('b', 'w1', 6, 62.5),
      ]),
    );
    var read = (await repo.workouts('u1')).single;
    expect(read.plannedSessionId, 's1');
    expect(read.sets.map((s) => s.id), ['a', 'b']);
    expect(read.sets.first.exercise, 'Développé couché');
    expect(read.sets.last.weightKg, 62.5);
    expect(read.sets.first.rpe, 8);

    // Série retirée : supprimée.
    await repo.saveWorkout(
      workout('w1', DateTime.utc(2026, 12, 18), [set('b', 'w1', 7, 62.5)]),
    );
    read = (await repo.workouts('u1')).single;
    expect(read.sets.single.reps, 7);
    final rows = await db.select(db.workoutSets).get();
    expect(rows.firstWhere((r) => r.id == 'a').deletedAt, now);
  });

  test('séances par période, plus récentes d’abord ; suppression', () async {
    await repo.saveWorkout(workout('w1', DateTime.utc(2026, 12, 1), []));
    await repo.saveWorkout(workout('w2', DateTime.utc(2026, 12, 15), []));
    expect((await repo.workouts('u1')).map((w) => w.id), ['w2', 'w1']);
    expect(
      (await repo.workouts(
        'u1',
        from: DateTime.utc(2026, 12, 10),
      )).map((w) => w.id),
      ['w2'],
    );
    await repo.deleteWorkout('w2');
    expect((await repo.workouts('u1')).map((w) => w.id), ['w1']);
    expect(await repo.workouts('u2'), isEmpty);
  });

  test('séance d’un autre profil refusée', () async {
    await repo.saveWorkout(workout('w1', DateTime.utc(2026, 12, 1), []));
    expect(
      () => repo.saveWorkout(
        Workout(
          id: 'w1',
          userId: 'u2',
          date: DateTime.utc(2026, 12, 1),
          createdAt: now,
          updatedAt: now,
        ),
      ),
      throwsArgumentError,
    );
  });

  test('séries invalides refusées par le modèle', () {
    expect(() => set('x', 'w1', 0, 60), throwsArgumentError);
    expect(() => set('x', 'w1', 5, -1), throwsArgumentError);
    expect(
      () => WorkoutSet(
        id: 'x',
        workoutId: 'w1',
        exercise: ' ',
        reps: 5,
        weightKg: 0,
      ),
      throwsArgumentError,
    );
    expect(
      () => WorkoutSet(
        id: 'x',
        workoutId: 'w1',
        exercise: 'Squat',
        reps: 5,
        weightKg: 100,
        rpe: 11,
      ),
      throwsArgumentError,
    );
  });

  test('séance par identifiant ; période bornée des deux côtés', () async {
    for (final (id, day) in [('w1', 1), ('w2', 10), ('w3', 20)]) {
      await repo.saveWorkout(workout(id, DateTime.utc(2026, 12, day), []));
    }
    expect(
      (await repo.workouts(
        'u1',
        from: DateTime.utc(2026, 12, 1),
        to: DateTime.utc(2026, 12, 10),
      )).map((w) => w.id),
      ['w2', 'w1'],
    );
    expect((await repo.workout('u1', 'w2'))!.date, DateTime.utc(2026, 12, 10));
    expect(await repo.workout('u2', 'w2'), isNull);
    await repo.deleteWorkout('w2');
    expect(await repo.workout('u1', 'w2'), isNull);
  });
}
