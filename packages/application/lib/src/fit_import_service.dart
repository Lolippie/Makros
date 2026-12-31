import 'dart:typed_data';

import 'package:makros_core/makros_core.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';

/// Raison de vérifier une série importée avant d'enregistrer.
enum FitSetWarning {
  /// Nom générique (catégorie Garmin) ou inconnu : à préciser.
  exerciseName,

  /// Charge absente alors que l'exercice en a une sur d'autres séries.
  missingWeight,

  /// Charge très inférieure aux autres séries de l'exercice : série
  /// d'échauffement, ou attribuée au mauvais exercice sur la montre.
  unusualWeight,
}

/// Aperçu d'un import : rien n'est enregistré.
class FitImportPreview {
  const FitImportPreview({
    required this.workout,
    required this.ignoredSets,
    required this.warnings,
    required this.existing,
  });

  /// Séance proposée, à corriger puis à enregistrer avec
  /// `StrengthService.logWorkout`.
  final Workout workout;

  /// Séries écartées : sans répétition, ou échauffement.
  final int ignoredSets;

  /// Séries à vérifier, par identifiant de série.
  final Map<String, FitSetWarning> warnings;

  /// Séance déjà enregistrée pour ce fichier, ou au contenu identique le
  /// même jour ; null si l'import est nouveau.
  final Workout? existing;
}

/// Fichier FIT valide mais sans série de musculation exploitable.
class NoStrengthSetsException implements Exception {
  const NoStrengthSetsException();

  @override
  String toString() => 'Aucune série de musculation dans ce fichier.';
}

/// Import d'une séance de musculation Garmin (fichier FIT d'origine) dans le
/// suivi des charges.
class FitImportService {
  FitImportService({required this.workouts, required this.settings});

  /// Une charge sous cette part de la médiane de l'exercice est signalée.
  static const unusualWeightRatio = 0.5;

  /// Nom provisoire d'un exercice non reconnu.
  static const unknownExercise = 'Exercice à préciser';

  final WorkoutRepository workouts;
  final ExerciseSettingsRepository settings;

  /// Lit [bytes] et propose une séance. Lève [FitFormatException] (fichier
  /// invalide) ou [NoStrengthSetsException]. Les exercices déjà renommés
  /// par l'utilisateur reçoivent leur nouveau nom.
  Future<FitImportPreview> preview(String userId, Uint8List bytes) async {
    final file = FitStrengthFile.parse(bytes);
    final id = file.workoutId(userId);
    final renames = await settings.renames(userId);
    final sets = <WorkoutSet>[];
    final warnings = <String, FitSetWarning>{};
    final withoutWeight = <WorkoutSet>[];
    for (final (index, source) in file.sets.indexed) {
      final reps = source.reps ?? 0;
      if (reps < 1 || source.category == fitWarmUpCategory) continue;
      final read = source.exercise ?? unknownExercise;
      final name = read.length > 100 ? read.substring(0, 100) : read;
      // Le nom provisoire couvre des exercices différents : jamais remplacé.
      final renamed = source.exercise == null
          ? null
          : renames[exerciseKeyOf(name)];
      final set = WorkoutSet(
        // Position dans le fichier : identifiant stable d'un import à l'autre.
        id: '$id-$index',
        workoutId: id,
        exercise: renamed ?? name,
        reps: reps.clamp(1, 1000),
        weightKg: (source.weightKg ?? 0).clamp(0, 1000).toDouble(),
      );
      sets.add(set);
      if (!source.named && renamed == null) {
        warnings[set.id] = FitSetWarning.exerciseName;
      }
      if (set.weightKg == 0) withoutWeight.add(set);
    }
    if (sets.isEmpty) throw const NoStrengthSetsException();

    final weights = <String, List<double>>{};
    for (final set in sets) {
      if (set.weightKg > 0) {
        (weights[set.exerciseKey] ??= []).add(set.weightKg);
      }
    }
    for (final set in sets) {
      final others = weights[set.exerciseKey];
      // Exercice au poids du corps : charge 0 partout, rien à signaler.
      if (others == null) continue;
      if (withoutWeight.contains(set)) {
        warnings.putIfAbsent(set.id, () => FitSetWarning.missingWeight);
      } else if (set.weightKg < _median(others) * unusualWeightRatio) {
        warnings.putIfAbsent(set.id, () => FitSetWarning.unusualWeight);
      }
    }

    final workout = Workout(
      id: id,
      userId: userId,
      date: civilDay(file.localStart),
      sets: List.unmodifiable(sets),
      createdAt: file.localStart,
      updatedAt: file.localStart,
    );
    return FitImportPreview(
      workout: workout,
      ignoredSets: file.sets.length - sets.length,
      warnings: Map.unmodifiable(warnings),
      existing: await _existing(workout),
    );
  }

  /// Même fichier (identifiant), ou même contenu le même jour : l'identifiant
  /// change quand les données locales sont rattachées à un compte.
  Future<Workout?> _existing(Workout workout) async {
    final sameDay = await workouts.workouts(
      workout.userId,
      from: workout.date,
      to: workout.date,
    );
    return await workouts.workout(workout.userId, workout.id) ??
        sameDay.where((w) => _sameSets(w.sets, workout.sets)).firstOrNull;
  }

  static bool _sameSets(List<WorkoutSet> a, List<WorkoutSet> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].exerciseKey != b[i].exerciseKey ||
          a[i].reps != b[i].reps ||
          a[i].weightKg != b[i].weightKg) {
        return false;
      }
    }
    return true;
  }

  static double _median(List<double> values) {
    final sorted = [...values]..sort();
    final middle = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[middle]
        : (sorted[middle - 1] + sorted[middle]) / 2;
  }
}
