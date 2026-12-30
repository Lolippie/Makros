import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  final today = DateTime.utc(2026, 12, 30);

  Workout session(
    String id,
    int daysAgo,
    List<(int, double)> sets, {
    String exercise = 'Développé couché',
  }) => Workout(
    id: id,
    userId: 'u',
    date: today.subtract(Duration(days: daysAgo)),
    sets: [
      for (final (i, (reps, kg)) in sets.indexed)
        WorkoutSet(
          id: '$id-$i',
          workoutId: id,
          exercise: exercise,
          reps: reps,
          weightKg: kg,
        ),
    ],
    createdAt: today,
    updatedAt: today,
  );

  final workouts = [
    session('live', 0, [(5, 20)]),
    session('last', 3, [(8, 22), (8, 22), (7, 22)]),
    session('month', 20, [(3, 24), (6, 24)]),
    session('old', 30, [(5, 30)]),
    session('other', 1, [(5, 100)], exercise: 'Squat'),
  ];

  ExerciseOverview? overview({int days = 30, String? current = 'live'}) =>
      exerciseOverview(
        workouts: workouts,
        exercise: 'développé  couché',
        today: today,
        periodDays: days,
        currentWorkoutId: current,
      );

  test('dernière séance série par série, hors séance en cours', () {
    final o = overview()!;
    expect(o.lastDate, DateTime.utc(2026, 12, 27));
    expect(o.lastSets.map((s) => (s.reps, s.weightKg)), [
      (8, 22.0),
      (8, 22.0),
      (7, 22.0),
    ]);
    expect(overview(current: null)!.lastDate, today);
  });

  test('plus lourd de la période, avec le plus de répétitions', () {
    final month = overview()!.heaviest!;
    expect((month.weightKg, month.reps), (24.0, 6));
    expect(overview(days: 31)!.heaviest!.weightKg, 30);
    expect(overview(days: 10)!.heaviest!.weightKg, 22);
  });

  test('aucune autre séance : null', () {
    expect(
      exerciseOverview(
        workouts: [workouts.first],
        exercise: 'Développé couché',
        today: today,
        currentWorkoutId: 'live',
      ),
      isNull,
    );
  });

  StrengthCurve curve(StrengthMetric? metric, {DateTime? from}) =>
      strengthCurve(
        workouts: workouts,
        exercise: 'Développé couché',
        today: today,
        from: from,
        metric: metric,
      );

  test('courbe de la charge, avec les répétitions, du plus ancien', () {
    final c = curve(null);
    expect(c.metric, StrengthMetric.weight);
    expect(c.points.map((p) => (p.value, p.best.reps)), [
      (30.0, 5),
      (24.0, 6),
      (22.0, 8),
      (20.0, 5),
    ]);
    expect(c.change, -10);
    expect(curve(null, from: DateTime.utc(2026, 12, 27)).points, hasLength(2));
  });

  test('autres courbes : répétitions, volume, maximum estimé', () {
    double last(StrengthMetric m) => curve(m).points[2].value;
    expect(last(StrengthMetric.reps), 8);
    expect(last(StrengthMetric.volume), 23 * 22);
    expect(last(StrengthMetric.estimatedMax), closeTo(27.87, 0.01));
  });

  test('poids du corps : répétitions ; courbe vide sans séance', () {
    final dips = strengthCurve(
      workouts: [
        session('d1', 9, [(6, 0)], exercise: 'Dips'),
        session('d2', 2, [(12, 0), (5, 0)], exercise: 'Dips'),
      ],
      exercise: 'dips',
      today: today,
    );
    expect(dips.metric, StrengthMetric.reps);
    expect((dips.points.last.value, dips.change), (12, 6));
    final empty = strengthCurve(workouts: [], exercise: 'x', today: today);
    expect((empty.points.length, empty.change), (0, null));
  });
}
