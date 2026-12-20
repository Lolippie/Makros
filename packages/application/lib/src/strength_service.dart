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
  });

  final WorkoutRepository workouts;
  final WeekPlanRepository weeks;
  final ProfileRepository profiles;

  /// Enregistre une séance. Si elle est rattachée à une séance prévue,
  /// celle-ci doit exister le même jour dans le planning de l'utilisateur.
  /// Vérifié seulement quand le rattachement ou le jour change : une
  /// ancienne séance reste modifiable après un changement de planning.
  Future<void> logWorkout(Workout workout) async {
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
  }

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
