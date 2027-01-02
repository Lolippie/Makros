import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import '../text.dart';
import '../widgets/tone.dart';

extension ActivityLevelText on ActivityLevel {
  String get label => switch (this) {
    ActivityLevel.sedentary => 'Presque toujours assis',
    ActivityLevel.lightlyActive => 'Assis, avec des trajets à pied',
    ActivityLevel.moderatelyActive => 'Souvent debout',
    ActivityLevel.veryActive => 'Toujours en mouvement',
    ActivityLevel.extraActive => 'Travail physique',
  };

  String get detail => switch (this) {
    ActivityLevel.sedentary => 'Moins de 5 000 pas par jour',
    ActivityLevel.lightlyActive => '5 000 à 7 500 pas',
    ActivityLevel.moderatelyActive =>
      '7 500 à 10 000 pas : vente, enseignement',
    ActivityLevel.veryActive =>
      '10 000 à 12 500 pas : service, soins, livraison',
    ActivityLevel.extraActive => 'Plus de 12 500 pas, ou des charges à porter',
  };
}

extension GoalTypeText on GoalType {
  String get label => switch (this) {
    GoalType.cut => 'Perdre du gras',
    GoalType.maintenance => 'Garder mon poids',
    GoalType.bulk => 'Prendre du muscle',
  };

  String get detail => switch (this) {
    GoalType.cut => 'En gardant ton muscle',
    GoalType.maintenance => 'Manger à ta faim, mieux répartir',
    GoalType.bulk => 'Avec un peu plus que tes besoins',
  };

  CardTone get tone => switch (this) {
    GoalType.cut => CardTone.lavande,
    GoalType.maintenance => CardTone.sauge,
    GoalType.bulk => CardTone.lilas,
  };

  /// « de moins » ou « de plus » que les besoins.
  String get direction => this == GoalType.cut ? 'de moins' : 'de plus';

  /// Pourcentages proposés, du plus doux au plus soutenu.
  List<(String, double)> get paces => switch (this) {
    GoalType.cut => const [('Doux', 10), ('Modéré', 15), ('Soutenu', 20)],
    GoalType.bulk => const [('Doux', 5), ('Modéré', 10), ('Soutenu', 15)],
    GoalType.maintenance => const [],
  };

  double get defaultPace => switch (this) {
    GoalType.cut =>
      defaultNutritionCalculationConfig.defaultCutDeficitPercentage,
    GoalType.bulk =>
      defaultNutritionCalculationConfig.defaultBulkSurplusPercentage,
    GoalType.maintenance => 0,
  };

  double get maximumPace => switch (this) {
    GoalType.cut => defaultNutritionCalculationConfig.maxCutDeficitPercentage,
    GoalType.bulk => defaultNutritionCalculationConfig.maxBulkSurplusPercentage,
    GoalType.maintenance => 0,
  };
}

extension GenderText on Gender {
  String get label => this == Gender.female ? 'Femme' : 'Homme';
}

extension SportTypeText on SportType {
  String get label => switch (this) {
    SportType.gym => 'Musculation',
    SportType.running => 'Course',
    SportType.walking => 'Marche',
    SportType.cycling => 'Vélo',
    SportType.swimming => 'Natation',
    SportType.cardio => 'Cardio',
    SportType.other => 'Autre',
  };
}

extension ActivityIntensityText on ActivityIntensity {
  String get label => switch (this) {
    ActivityIntensity.low => 'Léger',
    ActivityIntensity.moderate => 'Modéré',
    ActivityIntensity.high => 'Intense',
  };

  /// Repère pour juger l'effort : la parole, ou les repos en musculation.
  String hint(SportType sport) => switch ((sport, this)) {
    (SportType.gym, ActivityIntensity.low) => 'Charges légères, longs repos',
    (SportType.gym, ActivityIntensity.moderate) =>
      'Séries classiques, 1 à 3 min de repos',
    (SportType.gym, ActivityIntensity.high) => 'Circuit, très peu de repos',
    (_, ActivityIntensity.low) => 'Tu peux chanter',
    (_, ActivityIntensity.moderate) => 'Tu peux parler, pas chanter',
    (_, ActivityIntensity.high) => 'Quelques mots, pas plus',
  };
}

/// « 45 min », « 1 h », « 1 h 30 ».
String durationLabel(int minutes) {
  if (minutes < 60) return '$minutes min';
  final rest = minutes % 60;
  return '${minutes ~/ 60} h${rest == 0 ? '' : ' ${'$rest'.padLeft(2, '0')}'}';
}

extension UsualSportText on UsualSport {
  /// « Lun, mer, ven » puis « 1 h, effort modéré ».
  String get detail {
    final days = [for (final d in weekdays) weekdayShort(d).toLowerCase()]
        .join(', ');
    return '${weekdays.length == 7 ? 'Tous les jours' : capitalized(days)}\n'
        '${durationLabel(durationMinutes)}, '
        'effort ${intensity.label.toLowerCase()}';
  }
}

String capitalized(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

/// « 2 140 kcal ».
String kcalLabel(double kcal) => '${formatNumber(round10(kcal))} kcal';

/// Problème du poids visé, ou null.
String? targetWeightMessage(TargetWeightIssue? issue, double heightCm) =>
    switch (issue) {
      null => null,
      TargetWeightIssue.tooLow =>
        'Pour ta taille, Makros ne vise pas moins de '
            '${minimumHealthyWeightKg(heightCm).ceil()} kg : en dessous, le '
            'risque pour la santé augmente.',
      TargetWeightIssue.notBelowCurrent =>
        'Pour perdre du gras, vise moins que ton poids actuel.',
      TargetWeightIssue.notAboveCurrent =>
        'Pour prendre du muscle, vise plus que ton poids actuel.',
    };

/// Date « JJ/MM/AAAA » qui existe, ou null.
DateTime? parseShortDate(String text) {
  final m = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(text.trim());
  if (m == null) return null;
  final [day, month, year] = [for (var i = 1; i < 4; i++) int.parse(m[i]!)];
  final date = DateTime.utc(year, month, day);
  return date.month == month && date.day == day ? date : null;
}
