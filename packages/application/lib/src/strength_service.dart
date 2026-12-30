import 'package:makros_core/makros_core.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

/// Suivi des charges en musculation (décisions du 20 décembre 2026) :
/// séances réalisées, meilleure charge par exercice, constat neutre quand
/// elle ne progresse plus depuis 3 semaines.
class StrengthService {
  StrengthService({
    required this.workouts,
    required this.weeks,
    required this.profiles,
    required this.settings,
  });

  final WorkoutRepository workouts;
  final WeekPlanRepository weeks;
  final ProfileRepository profiles;
  final ExerciseSettingsRepository settings;

  /// Enregistre une séance. Si elle est rattachée à une séance prévue,
  /// celle-ci doit exister le même jour dans le planning de l'utilisateur.
  /// Vérifié seulement quand le rattachement ou le jour change : une
  /// ancienne séance reste modifiable après un changement de planning.
  Future<void> logWorkout(Workout workout) => workouts.atomically(() async {
    final sessionId = workout.plannedSessionId;
    final stored = await workouts.workout(workout.userId, workout.id);
    final unchanged =
        stored != null &&
        stored.plannedSessionId == sessionId &&
        stored.date == workout.date;
    if (sessionId != null && !unchanged) {
      final plan = await weeks.weekOf(workout.userId, workout.date);
      final planned = plan?.days
          .where((d) => civilDay(d.date) == workout.date)
          .expand((d) => d.sessions)
          .any((s) => s.id == sessionId);
      if (planned != true) {
        throw ArgumentError(
          'Séance prévue $sessionId absente du planning de ce jour.',
        );
      }
    }
    await workouts.saveWorkout(workout);
  });

  /// Ajoute (ou corrige, même [WorkoutSet.id]) une série de la séance
  /// [WorkoutSet.workoutId], créée au besoin au jour [date], et démarre le
  /// repos réglé pour l'exercice. Chaque série est enregistrée aussitôt :
  /// rien n'est perdu si l'app se ferme, ni si deux appels se croisent.
  Future<({Workout workout, RestTimer rest})> logSet(
    String userId,
    WorkoutSet set, {
    required DateTime date,
    required DateTime now,
    String? plannedSessionId,
    String? name,
  }) => workouts.atomically(() async {
    final stored = await workouts.workout(userId, set.workoutId);
    final sets = [...?stored?.sets];
    final index = sets.indexWhere((s) => s.id == set.id);
    index < 0 ? sets.add(set) : sets[index] = set;
    final workout = Workout(
      id: set.workoutId,
      userId: userId,
      date: stored?.date ?? date,
      plannedSessionId: stored?.plannedSessionId ?? plannedSessionId,
      name: stored?.name ?? name,
      notes: stored?.notes,
      sets: sets,
      createdAt: stored?.createdAt ?? now,
      updatedAt: now,
    );
    await logWorkout(workout);
    final chosen = await settings.effective(userId, set.exercise);
    final seconds = chosen.restSeconds ?? ExerciseSettings.defaultRestSeconds;
    return (
      workout: workout,
      rest: RestTimer.start(Duration(seconds: seconds), now: now),
    );
  });

  /// Retire une série ; une séance sans série est supprimée.
  Future<void> removeSet(String userId, String workoutId, String setId) =>
      workouts.atomically(() async {
        final stored = await workouts.workout(userId, workoutId);
        if (stored == null) return;
        final sets = [
          for (final s in stored.sets)
            if (s.id != setId) s,
        ];
        if (sets.isEmpty) return deleteWorkout(workoutId);
        await workouts.saveWorkout(
          Workout(
            id: stored.id,
            userId: userId,
            date: stored.date,
            plannedSessionId: stored.plannedSessionId,
            name: stored.name,
            notes: stored.notes,
            sets: sets,
            createdAt: stored.createdAt,
            updatedAt: stored.updatedAt,
          ),
        );
      });

  /// Renomme [from] en [to] dans tout l'historique. Si [to] existe déjà, les
  /// deux exercices sont fusionnés, sans retour possible : le front demande
  /// confirmation. Les prochains imports utilisent le nouveau nom. Renvoie
  /// le nombre de séries modifiées.
  Future<int> renameExercise(String userId, String from, String to) {
    final name = ExerciseSettings(userId: userId, exercise: to).exercise!;
    return workouts.atomically(() async {
      await settings.rename(userId, from, name);
      return workouts.renameExercise(userId, from, name);
    });
  }

  /// Repères de [exercise] : dernière séance, série par série, et plus lourd
  /// de la période réglée (30 jours par défaut). Null sans historique.
  Future<ExerciseOverview?> overview(
    String userId,
    String exercise, {
    required DateTime today,
    String? currentWorkoutId,
  }) async {
    final chosen = await settings.effective(userId, exercise);
    return exerciseOverview(
      workouts: await workouts.workouts(userId, to: today),
      exercise: exercise,
      today: today,
      periodDays:
          chosen.bestPeriodDays ?? ExerciseSettings.defaultBestPeriodDays,
      currentWorkoutId: currentWorkoutId,
    );
  }

  /// Courbe de progrès de [exercise] : [metric], sinon celle des réglages.
  Future<StrengthCurve> curve(
    String userId,
    String exercise, {
    required DateTime today,
    DateTime? from,
    StrengthMetric? metric,
  }) async => strengthCurve(
    workouts: await workouts.workouts(userId, from: from, to: today),
    exercise: exercise,
    today: today,
    from: from,
    metric: metric ?? (await settings.effective(userId, exercise)).metric,
  );

  Future<void> deleteWorkout(String workoutId) =>
      workouts.deleteWorkout(workoutId);

  /// Progression de chaque exercice au jour [today].
  Future<List<ExerciseProgress>> progress(
    String userId, {
    required DateTime today,
  }) async => strengthProgress(
    workouts: await workouts.workouts(userId, to: today),
    today: today,
  );

  /// Constats de stagnation au jour [today]. En sèche, le constat le
  /// précise ([StrengthStall.duringCut]) : garder ses charges est alors
  /// déjà un bon résultat.
  Future<List<StrengthStall>> stalls(
    String userId, {
    required DateTime today,
  }) async {
    final goal = (await profiles.activeGoal(userId, today))?.value;
    return strengthStalls(
      progress: await progress(userId, today: today),
      today: today,
      goalType: goal?.type,
    );
  }
}
