import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  final today = DateTime.utc(2026, 12, 20);
  var n = 0;

  /// Séance il y a [daysAgo] jours : (exercice, répétitions, charge).
  Workout workout(int daysAgo, List<(String, int, double)> sets) {
    final id = 'w${n++}';
    final date = today.subtract(Duration(days: daysAgo));
    return Workout(
      id: id,
      userId: 'u1',
      date: date,
      sets: [
        for (final (exercise, reps, kg) in sets)
          WorkoutSet(
            id: 's${n++}',
            workoutId: id,
            exercise: exercise,
            reps: reps,
            weightKg: kg,
          ),
      ],
      createdAt: date,
      updatedAt: date,
    );
  }

  test('meilleure charge, puis répétitions ; exercices regroupés', () {
    final p = strengthProgress(
      workouts: [
        workout(10, [('Squat', 5, 100), ('Squat', 3, 105)]),
        workout(5, [('squat ', 6, 105), ('Tractions', 8, 0)]),
        workout(2, [('SQUAT', 5, 100), ('Tractions', 10, 0)]),
        workout(-1, [('Squat', 1, 200)]), // demain : ignorée
      ],
      today: today,
    );
    expect(p.map((e) => e.exercise), ['SQUAT', 'Tractions']);
    final squat = p.first;
    expect(squat.best.weightKg, 105);
    expect(squat.best.reps, 6);
    expect(squat.best.date, DateTime.utc(2026, 12, 15));
    expect(squat.last.weightKg, 100);
    expect(squat.sessions, 3);
    expect(squat.history.map((s) => s.weightKg), [105, 105, 100]);
    // Poids du corps : progression en répétitions.
    expect(p.last.best.reps, 10);
  });

  test('stagnation : pas de record depuis 3 semaines, 3 séances', () {
    final p = strengthProgress(
      workouts: [
        workout(30, [('Développé couché', 5, 80)]),
        workout(18, [('Développé couché', 5, 77.5)]),
        workout(11, [('Développé couché', 5, 80)]),
        workout(4, [('Développé couché', 4, 80)]),
        // Progresse : aucun constat.
        workout(25, [('Squat', 5, 100)]),
        workout(3, [('Squat', 5, 102.5)]),
      ],
      today: today,
    );
    final stalls = strengthStalls(
      progress: p,
      today: today,
      goalType: GoalType.cut,
    );
    expect(stalls.single.exercise, 'Développé couché');
    expect(stalls.single.best.weightKg, 80);
    expect(stalls.single.sessionsSinceBest, 3);
    expect(stalls.single.duringCut, isTrue);
    expect(stalls.single.hints, contains(StrengthStallHint.deload));
  });

  test('pas de constat : record récent, exercice peu travaillé ou arrêté', () {
    List<StrengthStall> stalls(List<Workout> w) => strengthStalls(
      progress: strengthProgress(workouts: w, today: today),
      today: today,
    );
    // Record il y a 20 jours seulement.
    expect(
      stalls([
        workout(20, [('Rowing', 8, 60)]),
        workout(10, [('Rowing', 8, 60)]),
        workout(5, [('Rowing', 8, 60)]),
        workout(1, [('Rowing', 8, 60)]),
      ]),
      isEmpty,
    );
    // Deux séances seulement sur 3 semaines.
    expect(
      stalls([
        workout(40, [('Rowing', 8, 60)]),
        workout(10, [('Rowing', 8, 55)]),
        workout(3, [('Rowing', 8, 55)]),
      ]),
      isEmpty,
    );
    // Exercice arrêté depuis longtemps.
    expect(
      stalls([
        workout(90, [('Rowing', 8, 60)]),
        workout(80, [('Rowing', 8, 55)]),
        workout(70, [('Rowing', 8, 55)]),
        workout(60, [('Rowing', 8, 55)]),
      ]),
      isEmpty,
    );
  });
}
