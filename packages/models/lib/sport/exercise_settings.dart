import 'workout.dart';

/// Ce que montre la courbe de progrès d'un exercice.
enum StrengthMetric {
  /// Charge la plus lourde de la séance (kg).
  weight,

  /// Plus grand nombre de répétitions sur une série.
  reps,

  /// Volume : somme des répétitions × charge (kg).
  volume,

  /// Maximum estimé sur une répétition (kg), une estimation.
  estimatedMax,
}

/// Réglages du suivi des charges (décisions du 30 décembre 2026). Avec
/// [exercise] : propres à un exercice. Sans : réglages généraux. Un champ
/// null hérite du niveau au-dessus, puis des valeurs par défaut.
class ExerciseSettings {
  ExerciseSettings({
    required this.userId,
    String? exercise,
    this.restSeconds,
    this.bestPeriodDays,
    this.metric,
  }) : exercise = exercise?.trim().replaceAll(RegExp(r'\s+'), ' ') {
    if (userId.trim().isEmpty) throw ArgumentError('Réglage sans profil.');
    if (this.exercise case final name? when name.isEmpty || name.length > 100) {
      throw ArgumentError('Nom d’exercice : 1 à 100 caractères.');
    }
    if (restSeconds case final rest? when rest < 5 || rest > 3600) {
      throw ArgumentError.value(rest, 'restSeconds', '5 s à 1 h');
    }
    if (bestPeriodDays case final days? when days < 1 || days > 3650) {
      throw ArgumentError.value(days, 'bestPeriodDays', '1 à 3 650 jours');
    }
  }

  static const defaultRestSeconds = 120;
  static const defaultBestPeriodDays = 30;

  final String userId;

  /// Null pour les réglages généraux.
  final String? exercise;

  /// Repos entre deux séries.
  final int? restSeconds;

  /// Période du « plus lourd récent », en jours glissants.
  final int? bestPeriodDays;

  /// Courbe affichée ; sans choix : la charge, ou les répétitions pour un
  /// exercice au poids du corps.
  final StrengthMetric? metric;

  /// Clé de stockage ; vide pour les réglages généraux.
  String get exerciseKey => switch (exercise) {
    null => '',
    final name => exerciseKeyOf(name),
  };

  /// Réglages complétés par ceux de [general].
  ExerciseSettings inheriting(ExerciseSettings? general) => ExerciseSettings(
    userId: userId,
    exercise: exercise,
    restSeconds: restSeconds ?? general?.restSeconds,
    bestPeriodDays: bestPeriodDays ?? general?.bestPeriodDays,
    metric: metric ?? general?.metric,
  );
}
