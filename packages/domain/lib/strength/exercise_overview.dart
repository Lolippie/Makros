import 'dart:math';

import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

import 'strength_progress.dart';

/// Repères d'un exercice : la dernière séance, série par série, et la
/// charge la plus lourde de la période. Aucun objectif n'est proposé
/// (décision du 30 décembre 2026).
class ExerciseOverview {
  const ExerciseOverview({
    required this.lastDate,
    required this.lastSets,
    required this.heaviest,
    required this.periodDays,
  });

  final DateTime lastDate;
  final List<WorkoutSet> lastSets;

  /// Plus lourd sur [periodDays] jours, avec ses répétitions (à charge
  /// égale, le plus de répétitions) ; null si rien sur la période.
  final BestSet? heaviest;
  final int periodDays;
}

/// Repères de [exercise] au jour [today] sur [periodDays] jours glissants,
/// aujourd'hui compris. [currentWorkoutId] : séance en cours, exclue de
/// « la dernière fois ». Null si l'exercice n'a pas d'autre séance.
ExerciseOverview? exerciseOverview({
  required List<Workout> workouts,
  required String exercise,
  required DateTime today,
  int periodDays = ExerciseSettings.defaultBestPeriodDays,
  String? currentWorkoutId,
}) {
  final day = civilDay(today);
  final from = day.subtract(Duration(days: periodDays));
  final sessions = _sessions(workouts, exercise, until: day);
  final last = sessions
      .where((s) => s.workout.id != currentWorkoutId)
      .lastOrNull;
  if (last == null) return null;
  BestSet? heaviest;
  for (final s in sessions) {
    if (!s.workout.date.isAfter(from)) continue;
    final best = _heaviest(s.workout.date, s.sets);
    if (beatsSet(best.weightKg, best.reps, heaviest)) heaviest = best;
  }
  return ExerciseOverview(
    lastDate: last.workout.date,
    lastSets: List.unmodifiable(last.sets),
    heaviest: heaviest,
    periodDays: periodDays,
  );
}

/// Un point de la courbe : une séance. [best] permet d'afficher les
/// répétitions à côté de la charge.
typedef StrengthPoint = ({DateTime date, double value, BestSet best});

class StrengthCurve {
  const StrengthCurve({required this.metric, required this.points});

  final StrengthMetric metric;

  /// Du plus ancien au plus récent.
  final List<StrengthPoint> points;

  /// Écart entre le premier et le dernier point ; null avec moins de deux.
  double? get change =>
      points.length < 2 ? null : points.last.value - points.first.value;
}

/// Courbe de progrès de [exercise], une valeur par séance. Sans [metric] :
/// la charge, ou les répétitions si tout est au poids du corps. [from] :
/// début facultatif de la période.
StrengthCurve strengthCurve({
  required List<Workout> workouts,
  required String exercise,
  required DateTime today,
  DateTime? from,
  StrengthMetric? metric,
}) {
  final start = from == null ? null : civilDay(from);
  final sessions = [
    for (final s in _sessions(workouts, exercise, until: civilDay(today)))
      if (start == null || !s.workout.date.isBefore(start)) s,
  ];
  final bodyweight = sessions.every(
    (s) => s.sets.every((x) => x.weightKg == 0),
  );
  final shown =
      metric ?? (bodyweight ? StrengthMetric.reps : StrengthMetric.weight);
  return StrengthCurve(
    metric: shown,
    points: List.unmodifiable([
      for (final s in sessions)
        if (_value(s.sets, shown) case final value?)
          (
            date: s.workout.date,
            value: value,
            best: _heaviest(s.workout.date, s.sets),
          ),
    ]),
  );
}

double? _value(List<WorkoutSet> sets, StrengthMetric metric) =>
    switch (metric) {
      StrengthMetric.weight => sets.map((s) => s.weightKg).reduce(max),
      StrengthMetric.reps => sets.map((s) => s.reps).reduce(max).toDouble(),
      StrengthMetric.volume => sets.fold<double>(
        0,
        (sum, s) => sum + s.reps * s.weightKg,
      ),
      StrengthMetric.estimatedMax =>
        sets
            .map(_estimatedMax)
            .nonNulls
            .fold(null, (a, b) => a == null ? b : max(a, b)),
    };

/// Formule d'Epley, peu fiable au-delà de 12 répétitions : ignorée alors,
/// comme au poids du corps.
double? _estimatedMax(WorkoutSet set) {
  if (set.weightKg == 0 || set.reps > 12) return null;
  return set.reps == 1 ? set.weightKg : set.weightKg * (1 + set.reps / 30);
}

/// Séances contenant [exercise] jusqu'à [until], de la plus ancienne à la
/// plus récente, réduites à ses séries.
List<({Workout workout, List<WorkoutSet> sets})> _sessions(
  List<Workout> workouts,
  String exercise, {
  required DateTime until,
}) {
  final key = exerciseKeyOf(exercise);
  return [
    for (final w in workouts)
      if (!w.date.isAfter(until))
        if (w.sets.where((s) => s.exerciseKey == key).toList() case final sets
            when sets.isNotEmpty)
          (workout: w, sets: sets),
  ]..sort((a, b) {
    final byDay = a.workout.date.compareTo(b.workout.date);
    return byDay != 0
        ? byDay
        : a.workout.createdAt.compareTo(b.workout.createdAt);
  });
}

BestSet _heaviest(DateTime date, List<WorkoutSet> sets) => sets
    .map((s) => (date: date, weightKg: s.weightKg, reps: s.reps))
    .reduce((a, b) => beatsSet(b.weightKg, b.reps, a) ? b : a);
