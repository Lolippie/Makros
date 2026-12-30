import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

/// Suivi des charges (décisions du 20 décembre 2026) : meilleure charge par
/// exercice, et constat neutre quand elle ne progresse plus.
///
/// Une série bat une autre si elle est plus lourde, ou aussi lourde avec
/// plus de répétitions : un exercice au poids du corps (charge 0) progresse
/// donc en répétitions.

/// Constat de stagnation : aucun record depuis 21 jours…
const strengthStallDays = 21;

/// … alors que l'exercice a été travaillé au moins 3 fois sur cette période.
const minimumStallSessions = 3;

/// Meilleure série d'un jour ou d'une période.
typedef BestSet = ({DateTime date, double weightKg, int reps});

/// Vrai si ([weightKg], [reps]) bat [b] : plus lourd, ou aussi lourd avec
/// plus de répétitions.
bool beatsSet(double weightKg, int reps, BestSet? b) =>
    b == null ||
    weightKg > b.weightKg ||
    (weightKg == b.weightKg && reps > b.reps);

class ExerciseProgress {
  const ExerciseProgress({
    required this.exercise,
    required this.best,
    required this.last,
    required this.history,
    required this.sessions,
  });

  /// Nom affiché : celui de la séance la plus récente.
  final String exercise;

  /// Record : meilleure charge (puis répétitions) et sa date.
  final BestSet best;

  /// Meilleure série de la dernière séance.
  final BestSet last;

  /// Meilleure série de chaque séance, de la plus ancienne à la plus
  /// récente (courbe de progression).
  final List<BestSet> history;
  final int sessions;
}

/// Progression de chaque exercice, du plus récemment travaillé au plus
/// ancien. Les séances après [today] sont ignorées.
List<ExerciseProgress> strengthProgress({
  required List<Workout> workouts,
  required DateTime today,
}) {
  final day = civilDay(today);
  final sorted = workouts.where((w) => !w.date.isAfter(day)).toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  final names = <String, String>{};
  final byExercise = <String, List<BestSet>>{};
  for (final workout in sorted) {
    final bestOfWorkout = <String, BestSet>{};
    for (final set in workout.sets) {
      final key = set.exerciseKey;
      names[key] = set.exercise;
      if (beatsSet(set.weightKg, set.reps, bestOfWorkout[key])) {
        bestOfWorkout[key] = (
          date: workout.date,
          weightKg: set.weightKg,
          reps: set.reps,
        );
      }
    }
    for (final MapEntry(:key, :value) in bestOfWorkout.entries) {
      byExercise.putIfAbsent(key, () => []).add(value);
    }
  }
  final result = [
    for (final MapEntry(:key, value: history) in byExercise.entries)
      ExerciseProgress(
        exercise: names[key]!,
        best: history.reduce((a, b) => beatsSet(b.weightKg, b.reps, a) ? b : a),
        last: history.last,
        history: List.unmodifiable(history),
        sessions: history.length,
      ),
  ]..sort((a, b) => b.last.date.compareTo(a.last.date));
  return result;
}

/// Pistes proposées avec un constat de stagnation, sans jugement.
enum StrengthStallHint {
  /// Semaine allégée (charges et volume réduits) avant de reprendre.
  deload,

  /// Changer de plage de répétitions ou de variante.
  varyReps,

  /// Sommeil, récupération et apport en protéines.
  recovery,
}

/// Constat neutre : pas de nouveau record depuis 3 semaines.
class StrengthStall {
  const StrengthStall({
    required this.exercise,
    required this.best,
    required this.sessionsSinceBest,
    required this.duringCut,
    required this.hints,
  });

  final String exercise;
  final BestSet best;
  final int sessionsSinceBest;

  /// En sèche, garder ses charges est déjà un bon résultat : à dire.
  final bool duringCut;
  final List<StrengthStallHint> hints;
}

/// Exercices sans record depuis [strengthStallDays] jours, travaillés au
/// moins [minimumStallSessions] fois sur ces 21 jours (un exercice
/// abandonné ne donne pas de constat).
List<StrengthStall> strengthStalls({
  required List<ExerciseProgress> progress,
  required DateTime today,
  GoalType? goalType,
}) {
  final day = civilDay(today);
  final limit = day.subtract(const Duration(days: strengthStallDays));
  return [
    for (final p in progress)
      if (!p.best.date.isAfter(limit))
        // Exercice toujours travaillé : 3 séances au moins sur la période.
        if (p.history.where((s) => s.date.isAfter(limit)).length >=
            minimumStallSessions)
          if (p.history.where((s) => s.date.isAfter(p.best.date)).length
              case final since)
            StrengthStall(
              exercise: p.exercise,
              best: p.best,
              sessionsSinceBest: since,
              duringCut: goalType == GoalType.cut,
              hints: const [
                StrengthStallHint.deload,
                StrengthStallHint.varyReps,
                StrengthStallHint.recovery,
              ],
            ),
  ];
}
