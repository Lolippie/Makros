import 'package:drift/native.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

import '../../data/test/support/fit_builder.dart';

void main() {
  const user = 'u1';
  final start = DateTime.utc(2026, 12, 30, 17);
  late MakrosDatabase db;
  late WorkoutRepository workouts;
  late ExerciseSettingsRepository settings;
  late FitImportService service;

  setUp(() {
    db = MakrosDatabase(NativeDatabase.memory());
    workouts = WorkoutRepository(db, clock: () => start);
    settings = ExerciseSettingsRepository(db, clock: () => start);
    service = FitImportService(workouts: workouts, settings: settings);
  });
  tearDown(() => db.close());

  final file = buildFit(
    startUtc: start,
    titles: {(7, 30): 'Curl poignet', (30, 2): 'Dips'},
    sets: [
      fakeSet(31, 63, 5, 1), // échauffement
      fakeSet(7, 30, 12, 15),
      fakeRest,
      fakeSet(7, 30, 0, 15), // appui trop rapide
      fakeSet(7, 30, 10, 15),
      fakeSet(7, 30, 6, 5.5), // mauvais exercice sur la montre ?
      fakeSet(7, 30, 8, null),
      fakeSet(30, 2, 6, 0),
      fakeSet(30, 2, 12, null),
      fakeSet(28, 1, 5, 60),
    ],
  );

  test('propose les séries utiles et signale les douteuses', () async {
    final preview = await service.preview(user, file);
    expect(preview.workout.date, DateTime.utc(2026, 12, 30));
    expect(preview.ignoredSets, 2);
    expect(
      [
        for (final s in preview.workout.sets)
          (s.exercise, s.reps, s.weightKg, preview.warnings[s.id]),
      ],
      [
        ('Curl poignet', 12, 15.0, null),
        ('Curl poignet', 10, 15.0, null),
        ('Curl poignet', 6, 5.5, FitSetWarning.unusualWeight),
        ('Curl poignet', 8, 0.0, FitSetWarning.missingWeight),
        // Poids du corps : rien à signaler.
        ('Dips', 6, 0.0, null),
        ('Dips', 12, 0.0, null),
        ('Squat', 5, 60.0, FitSetWarning.exerciseName),
      ],
    );
    expect(preview.existing, isNull);
    expect(await workouts.workouts(user), isEmpty);
  });

  test('exercice renommé : nouveau nom repris à l’import', () async {
    await settings.rename(user, 'squat', 'Squat barre');
    final preview = await service.preview(user, file);
    final last = preview.workout.sets.last;
    expect(last.exercise, 'Squat barre');
    expect(preview.warnings[last.id], isNull);
  });

  test('réimporter le même fichier retrouve la séance, sans doublon', () async {
    final first = await service.preview(user, file);
    await workouts.saveWorkout(first.workout);
    final second = await service.preview(user, file);
    expect(second.existing?.id, first.workout.id);
    await workouts.saveWorkout(second.workout);
    expect(await workouts.workouts(user), hasLength(1));
  });

  test('même contenu le même jour sous un autre identifiant', () async {
    final preview = await service.preview(user, file);
    await workouts.saveWorkout(
      Workout(
        id: 'autre',
        userId: user,
        date: preview.workout.date,
        sets: [
          for (final (i, s) in preview.workout.sets.indexed)
            WorkoutSet(
              id: 's$i',
              workoutId: 'autre',
              exercise: s.exercise,
              reps: s.reps,
              weightKg: s.weightKg,
            ),
        ],
        createdAt: start,
        updatedAt: start,
      ),
    );
    expect((await service.preview(user, file)).existing?.id, 'autre');
  });

  test('refuse une activité sans série de musculation', () {
    expect(
      service.preview(user, buildFit(startUtc: start)),
      throwsA(isA<NoStrengthSetsException>()),
    );
  });
}
