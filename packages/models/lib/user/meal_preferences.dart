/// Régime alimentaire déclaré.
enum Diet { omnivore, pescetarian, vegetarian, vegan }

/// Budget courses indicatif.
enum FoodBudget { tight, medium, free }

/// Préférences alimentaires (USR-04), utilisées pour proposer des repas.
///
/// Décision du 20 décembre 2026 : stockées et synchronisées pour
/// pré-remplir chaque génération ; [allergies] sert aussi au filtre côté
/// app, en plus de la consigne donnée à l'IA.
class MealPreferences {
  MealPreferences({
    required this.userId,
    this.diet = Diet.omnivore,
    List<String> allergies = const [],
    List<String> exclusions = const [],
    List<String> likes = const [],
    this.maxPrepMinutes,
    List<String> equipment = const [],
    this.servingsPerMeal = 1,
    this.budget,
    required this.createdAt,
    required this.updatedAt,
  }) : allergies = _clean(allergies),
       exclusions = _clean(exclusions),
       likes = _clean(likes),
       equipment = _clean(equipment) {
    final minutes = maxPrepMinutes;
    if (minutes != null && minutes <= 0) {
      throw ArgumentError.value(minutes, 'maxPrepMinutes');
    }
    if (servingsPerMeal <= 0) {
      throw ArgumentError.value(servingsPerMeal, 'servingsPerMeal');
    }
  }

  final String userId;
  final Diet diet;

  /// Allergies et intolérances : exclues absolument.
  final List<String> allergies;

  /// Aliments non aimés.
  final List<String> exclusions;

  /// Aliments ou cuisines appréciés.
  final List<String> likes;
  final int? maxPrepMinutes;

  /// Matériel de cuisine disponible (four, micro-ondes…).
  final List<String> equipment;

  /// Portions cuisinées par repas (> 1 : plusieurs personnes ou restes).
  final int servingsPerMeal;
  final FoodBudget? budget;

  final DateTime createdAt;
  final DateTime updatedAt;

  /// Entrées nettoyées : sans blancs ni doublons (casse ignorée), triées.
  static List<String> _clean(List<String> values) {
    final seen = <String>{};
    final out = <String>[];
    for (final raw in values) {
      final value = raw.trim();
      if (value.isEmpty || !seen.add(value.toLowerCase())) continue;
      out.add(value);
    }
    out.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return List.unmodifiable(out);
  }
}
