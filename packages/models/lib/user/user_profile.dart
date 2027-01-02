import '../common/field_update.dart';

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

  /// Maintien indiqué par l'utilisateur (kcal par jour, sport compris) :
  /// remplace l'estimation. Null : maintien estimé par la formule.
  final double? maintenanceKcal;

  /// Plus de calories les jours de sport ; sinon, la même cible tous les
  /// jours. Le total de la semaine est identique.
  final bool variesWithSport;

  static const minimumMaintenanceKcal = 1000.0;
  static const maximumMaintenanceKcal = 6000.0;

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
    this.maintenanceKcal,
    this.variesWithSport = true,
  });

  UserProfile copyWith({
    DateTime? birthDate,
    double? height,
    Gender? gender,
    ActivityLevel? activityLevel,
    bool? pregnantOrBreastfeeding,
    FieldUpdate<double?> maintenanceKcal = const KeepField<double?>(),
    bool? variesWithSport,
  }) => UserProfile(
    userId: userId,
    birthDate: birthDate ?? this.birthDate,
    height: height ?? this.height,
    gender: gender ?? this.gender,
    activityLevel: activityLevel ?? this.activityLevel,
    pregnantOrBreastfeeding:
        pregnantOrBreastfeeding ?? this.pregnantOrBreastfeeding,
    maintenanceKcal: switch (maintenanceKcal) {
      KeepField<double?>() => this.maintenanceKcal,
      SetField<double?>(:final value) => value,
    },
    variesWithSport: variesWithSport ?? this.variesWithSport,
    firstName: firstName,
    lastName: lastName,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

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
