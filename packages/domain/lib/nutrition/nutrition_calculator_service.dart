import 'dart:math';

import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

import 'config/nutrition_calculation_config.dart';
import 'goal_safety.dart';
import 'results/nutrition_calculation_result.dart';

class NutritionCalculatorService {
  const NutritionCalculatorService({
    this.config = defaultNutritionCalculationConfig,
  });

  final NutritionCalculationConfig config;

  /// Estime la dépense énergétique de repos selon Mifflin-St Jeor.
  double calculateRestingEnergyExpenditure({
    required UserProfile profile,
    required double weightKg,
    required DateTime referenceDate,
  }) {
    _validateConfig();
    _validatePositive(weightKg, 'Le poids');
    _validatePositive(profile.height, 'La taille');

    final calculationDate = referenceDate;
    final age = _calculateAge(
      birthDate: profile.birthDate,
      referenceDate: calculationDate,
    );
    if (age < 0 ||
        (age == 0 &&
            civilDay(profile.birthDate).isAfter(civilDay(calculationDate)))) {
      throw ArgumentError(
        'La date de naissance ne peut pas être dans le futur.',
      );
    }

    final genderConstant = switch (profile.gender) {
      Gender.male => 5.0,
      Gender.female => -161.0,
    };

    final result =
        (10 * weightKg) + (6.25 * profile.height) - (5 * age) + genderConstant;
    return _requireFinitePositive(result, 'La dépense énergétique de repos');
  }

  int _calculateAge({
    required DateTime birthDate,
    required DateTime referenceDate,
  }) {
    var age = referenceDate.year - birthDate.year;
    if (referenceDate.month < birthDate.month ||
        (referenceDate.month == birthDate.month &&
            referenceDate.day < birthDate.day)) {
      age--;
    }
    return age;
  }

  /// Dépense habituelle hors séances sportives planifiées.
  double calculateDailyBaselineCalories({
    required double restingEnergyExpenditureKcal,
    required ActivityLevel activityLevel,
  }) {
    _validateConfig();
    _validatePositive(
      restingEnergyExpenditureKcal,
      'La dépense énergétique de repos',
    );
    final factor = config.nonExerciseActivityFactors[activityLevel];
    if (factor == null) {
      throw ArgumentError('Coefficient absent pour $activityLevel.');
    }
    return _requireFinitePositive(
      restingEnergyExpenditureKcal * factor,
      'La dépense énergétique quotidienne hors sport',
    );
  }

  /// Dépense sportive nette estimée au-dessus du repos (MET - 1), dont seule
  /// la part [NutritionCalculationConfig.exerciseCaloriesShare] est comptée.
  double calculateSessionCalories({
    required double weightKg,
    required int durationMinutes,
    required double metValue,
  }) {
    _validateConfig();
    _validatePositive(weightKg, 'Le poids');
    if (durationMinutes <= 0) {
      throw ArgumentError('La durée doit être positive.');
    }
    if (!metValue.isFinite || metValue < 1) {
      throw ArgumentError('La valeur MET doit être supérieure ou égale à 1.');
    }
    final result =
        (metValue - 1) *
        1.05 *
        weightKg *
        (durationMinutes / 60) *
        config.exerciseCaloriesShare;
    return _requireFiniteNonNegative(result, 'Les calories de séance');
  }

  double getMetValue({
    required SportType sportType,
    required ActivityIntensity intensity,
  }) {
    _validateConfig();
    final metValue = config.sportMetValues[sportType]?[intensity];
    if (metValue == null) {
      throw ArgumentError('MET absent pour $sportType avec $intensity.');
    }
    return metValue;
  }

  /// Dépense sportive nette d'une journée : somme de ses séances.
  /// Deux séances d'une même journée ne peuvent pas partager un identifiant.
  double calculateDayExerciseCalories({
    required double weightKg,
    required PlannedActiveDay day,
  }) {
    _validateConfig();
    _validatePositive(weightKg, 'Le poids');
    final sessionIds = <String>{};
    var total = 0.0;
    for (final session in day.sessions) {
      if (session.id.trim().isEmpty || !sessionIds.add(session.id)) {
        throw ArgumentError(
          'Identifiant de séance vide ou dupliqué : ${session.id}.',
        );
      }
      total += calculateSessionCalories(
        weightKg: weightKg,
        durationMinutes: session.durationMinutes,
        metValue: getMetValue(
          sportType: session.sportType,
          intensity: session.intensity,
        ),
      );
      _requireFiniteNonNegative(total, 'La dépense sportive du jour');
    }
    return total;
  }

  /// Somme des dépenses des séances d'une période glissante de 7 jours.
  /// Le service n’impose pas que les dates soient liées à referenceDate :
  /// l’appelant choisit la période de 7 jours à analyser.
  double calculateWeeklyExerciseCalories({
    required double weightKg,
    required List<PlannedActiveDay> plannedDays,
  }) {
    _validateConfig();
    _validatePositive(weightKg, 'Le poids');
    _validateWeeklyDates(plannedDays);
    var totalCalories = 0.0;

    for (final day in plannedDays) {
      totalCalories += calculateDayExerciseCalories(
        weightKg: weightKg,
        day: day,
      );
      _requireFiniteNonNegative(totalCalories, 'Le total sportif hebdomadaire');
    }
    return totalCalories;
  }

  void _validateWeeklyDates(List<PlannedActiveDay> plannedDays) {
    if (plannedDays.isEmpty) return;
    final dates = plannedDays.map((day) => civilDay(day.date)).toList();
    if (dates.toSet().length != dates.length) {
      throw ArgumentError(
        'Le planning contient plusieurs entrées pour une même journée.',
      );
    }
    dates.sort();
    if (dates.last.difference(dates.first).inDays > 6) {
      throw ArgumentError(
        'Les journées doivent appartenir à une même période de 7 jours.',
      );
    }
  }

  double getAdjustmentPercentage(UserGoal goal) {
    _validateConfig();
    final percentage = goal.calorieAdjustmentPercentage;
    switch (goal.type) {
      case GoalType.cut:
        final value = percentage ?? config.defaultCutDeficitPercentage;
        _validateAdjustment(value, config.maxCutDeficitPercentage, 'déficit');
        return -value;
      case GoalType.bulk:
        final value = percentage ?? config.defaultBulkSurplusPercentage;
        _validateAdjustment(value, config.maxBulkSurplusPercentage, 'surplus');
        return value;
      case GoalType.maintenance:
        // Un pourcentage éventuellement stocké n'est pas appliqué au maintien.
        return 0;
    }
  }

  NutritionCalculationResult calculate({
    required UserProfile profile,
    required UserGoal goal,
    required double currentWeightKg,
    required List<PlannedActiveDay> plannedDays,
    required DateTime referenceDate,
    double maintenanceCorrectionKcal = 0,
  }) {
    _validateConfig();
    if (_calculateAge(
          birthDate: profile.birthDate,
          referenceDate: referenceDate,
        ) <
        config.minimumAdultAge) {
      throw ArgumentError(
        'Calculs réservés aux adultes (${config.minimumAdultAge} ans et plus).',
      );
    }
    if (!maintenanceCorrectionKcal.isFinite) {
      throw ArgumentError.value(
        maintenanceCorrectionKcal,
        'maintenanceCorrectionKcal',
      );
    }
    if (profile.userId.trim().isEmpty || goal.userId.trim().isEmpty) {
      throw ArgumentError(
        'Les identifiants utilisateur ne peuvent pas être vides.',
      );
    }
    if (profile.userId != goal.userId) {
      throw ArgumentError(
        'Le profil et l’objectif doivent appartenir au même utilisateur.',
      );
    }
    _validatePositive(currentWeightKg, 'Le poids actuel');
    final restingEnergy = calculateRestingEnergyExpenditure(
      profile: profile,
      weightKg: currentWeightKg,
      referenceDate: referenceDate,
    );
    final dailyBaselineCalories = calculateDailyBaselineCalories(
      restingEnergyExpenditureKcal: restingEnergy,
      activityLevel: profile.activityLevel,
    );
    final weeklyExerciseCalories = calculateWeeklyExerciseCalories(
      weightKg: currentWeightKg,
      plannedDays: plannedDays,
    );
    final averageDailyExerciseCalories = _requireFiniteNonNegative(
      weeklyExerciseCalories / 7,
      'La moyenne sportive quotidienne',
    );
    // Un maintien indiqué par l'utilisateur remplace l'estimation, sport
    // compris ; la correction mesurée s'applique ensuite à lui.
    final estimatedMaintenance =
        profile.maintenanceKcal ??
        dailyBaselineCalories + averageDailyExerciseCalories;
    // Correction par la dépense mesurée, bornée (décision du
    // 20 décembre 2026) : les formules se trompent de ±10 à 15 %.
    final bound =
        estimatedMaintenance * config.maxMaintenanceCorrectionFraction;
    final correction = maintenanceCorrectionKcal.clamp(-bound, bound);
    final maintenanceCalories = _requireFinitePositive(
      estimatedMaintenance + correction,
      'Le maintien calorique',
    );
    // Grossesse, allaitement ou maigreur : jamais de déficit.
    final deficitBlocked =
        goal.type == GoalType.cut &&
        weightLossBlock(profile, currentWeightKg) != null;
    final adjustmentPercentage = deficitBlocked
        ? 0.0
        : getAdjustmentPercentage(goal);
    final minimumCalories = max(restingEnergy, switch (profile.gender) {
      Gender.female => config.minimumCaloriesFemale,
      Gender.male => config.minimumCaloriesMale,
    });
    final rawTarget = maintenanceCalories * (1 + adjustmentPercentage / 100);
    final targetCalories = _requireFinitePositive(
      max(rawTarget, minimumCalories),
      'La cible calorique',
    );

    return NutritionCalculationResult(
      minimumCaloriesKcal: minimumCalories,
      floorApplied: rawTarget < minimumCalories,
      maintenanceCorrectionKcal: correction.toDouble(),
      deficitBlocked: deficitBlocked,
      restingEnergyExpenditureKcal: restingEnergy,
      dailyBaselineCaloriesKcal: dailyBaselineCalories,
      weeklyExerciseCaloriesKcal: weeklyExerciseCalories,
      averageDailyExerciseCaloriesKcal: averageDailyExerciseCalories,
      maintenanceCaloriesKcal: maintenanceCalories,
      targetCaloriesKcal: targetCalories,
      adjustmentPercentage: adjustmentPercentage,
    );
  }

  void _validateConfig() => config.validate();

  void _validateAdjustment(double value, double maximum, String label) {
    if (!value.isFinite || value < 0 || value > maximum) {
      throw ArgumentError('Le $label doit être compris entre 0 et $maximum %.');
    }
  }

  void _validatePositive(double value, String label) {
    if (!value.isFinite || value <= 0) {
      throw ArgumentError('$label doit être une valeur positive et valide.');
    }
  }

  double _requireFinitePositive(double value, String label) {
    if (!value.isFinite || value <= 0) {
      throw StateError('$label calculé est invalide.');
    }
    return value;
  }

  double _requireFiniteNonNegative(double value, String label) {
    if (!value.isFinite || value < 0) {
      throw StateError('$label calculé est invalide.');
    }
    return value;
  }
}
