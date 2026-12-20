import 'package:makros_core/makros_core.dart';

/// Séance de musculation réalisée (décisions du 20 décembre 2026) : une
/// liste de séries. Peut être rattachée à la séance prévue du jour
/// ([plannedSessionId], facultatif, simple référence : la séance prévue
/// peut être remplacée sans effacer l'historique).
class Workout {
  Workout({
    required this.id,
    required this.userId,
    required DateTime date,
    this.plannedSessionId,
    this.name,
    this.notes,
    this.sets = const [],
    required this.createdAt,
    required this.updatedAt,
  }) : date = civilDay(date) {
    if (id.trim().isEmpty || userId.trim().isEmpty) {
      throw ArgumentError('Séance sans identifiant.');
    }
    final ids = <String>{};
    for (final set in sets) {
      if (set.workoutId != id) {
        throw ArgumentError('Série ${set.id} d’une autre séance.');
      }
      if (!ids.add(set.id)) throw ArgumentError('Série en double.');
    }
  }

  final String id;
  final String userId;

  /// Jour civil de la séance.
  final DateTime date;
  final String? plannedSessionId;
  final String? name;
  final String? notes;

  /// Séries dans l'ordre de réalisation.
  final List<WorkoutSet> sets;

  final DateTime createdAt;
  final DateTime updatedAt;
}

/// Une série : exercice, répétitions, charge, ressenti facultatif.
class WorkoutSet {
  WorkoutSet({
    required this.id,
    required this.workoutId,
    required String exercise,
    required this.reps,
    required this.weightKg,
    this.rpe,
  }) : exercise = exercise.trim().replaceAll(RegExp(r'\s+'), ' ') {
    if (this.exercise.isEmpty) throw ArgumentError('Exercice sans nom.');
    if (this.exercise.length > 100) {
      throw ArgumentError('Nom d’exercice trop long (100 caractères).');
    }
    if (reps < 1 || reps > 1000) {
      throw ArgumentError.value(reps, 'reps', 'entre 1 et 1 000');
    }
    if (!weightKg.isFinite || weightKg < 0 || weightKg > 1000) {
      throw ArgumentError.value(weightKg, 'weightKg', 'entre 0 et 1 000 kg');
    }
    if (rpe != null && (!rpe!.isFinite || rpe! < 1 || rpe! > 10)) {
      throw ArgumentError.value(rpe, 'rpe', 'entre 1 et 10');
    }
  }

  final String id;
  final String workoutId;

  /// Nom libre de l'exercice, espaces normalisés. Les exercices sont
  /// regroupés sans tenir compte de la casse ([exerciseKey]).
  final String exercise;
  final int reps;

  /// Charge ajoutée en kg ; 0 pour un exercice au poids du corps.
  final double weightKg;

  /// Ressenti de l'effort, de 1 à 10 (facultatif).
  final double? rpe;

  String get exerciseKey => exerciseKeyOf(exercise);
}

/// Clé de regroupement d'un exercice : minuscules, espaces normalisés.
String exerciseKeyOf(String exercise) =>
    exercise.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
