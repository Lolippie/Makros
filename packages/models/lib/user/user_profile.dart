enum Gender { male, female }

enum ActivityLevel {
  sedentary,
  lightlyActive,
  moderatelyActive,
  veryActive,
  extraActive,
}

class UserProfile {
  final String userId;

  // Informations personnelles
  final DateTime birthDate;
  final double height; // En cm
  final Gender gender;
  final ActivityLevel activityLevel;

  /// Grossesse ou allaitement : aucun déficit calorique n'est appliqué et
  /// l'app conseille un suivi par un professionnel de santé.
  final bool pregnantOrBreastfeeding;

  // Informations complémentaires
  final String? firstName;
  final String? lastName;

  // Dates
  final DateTime createdAt;
  final DateTime updatedAt;

  const UserProfile({
    required this.userId,
    required this.birthDate,
    required this.height,
    required this.gender,
    this.firstName,
    this.lastName,
    required this.createdAt,
    required this.updatedAt,
    required this.activityLevel,
    this.pregnantOrBreastfeeding = false,
  });

  // L'âge n'est pas exposé ici : il dépend de la date d'analyse, que
  // NutritionCalculatorService reçoit explicitement (pas d'horloge implicite).

  // Nom complet
  String get fullName {
    return [
      firstName,
      lastName,
    ].whereType<String>().where((name) => name.isNotEmpty).join(' ');
  }
}
