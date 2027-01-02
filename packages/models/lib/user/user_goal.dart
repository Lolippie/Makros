import 'package:makros_core/makros_core.dart';

import '../common/field_update.dart';
import '../common/measurement_method_normalizer.dart';
import 'user_goal_validation.dart';

enum GoalType { cut, bulk, maintenance }

/// Durée d'un diet break : 10 jours au maintien.
const dietBreakDurationDays = 10;

/// Objectif et ses atteintes historiques.
///
/// `type`, `startDate`, `id` et `userId` ne sont pas modifiables via copyWith.
/// Un changement de stratégie ou de date de début crée un nouvel objectif.
/// Les dates sont interprétées comme jours civils de l'utilisateur :
/// le code appelant doit fournir `asOf` dans cette même convention.
class UserGoal {
  final String id;
  final String userId;
  final GoalType type;
  final double? targetWeight;
  final double? targetBodyFatPercentage;

  /// Valeur éventuellement brute si construite directement depuis la base.
  /// Les comparaisons passent par normalizeMeasurementMethod.
  final String? targetBodyFatMeasurementMethod;
  final bool targetWeightAchieved;
  final bool targetBodyFatPercentageAchieved;
  final DateTime? targetWeightAchievedAt;
  final DateTime? targetBodyFatPercentageAchievedAt;
  final DateTime startDate;
  final DateTime? endDate;
  final double? calorieAdjustmentPercentage;

  /// Protéines et lipides choisis par l'utilisateur, en g par kilo ; null
  /// tous les deux : valeurs conseillées pour l'objectif.
  final double? proteinGramsPerKg;
  final double? fatGramsPerKg;

  /// Bornes des valeurs choisies.
  static const proteinRange = (min: 1.2, max: 3.0);
  static const fatRange = (min: 0.6, max: 2.0);

  /// Premier jour d'un diet break (sèche seulement, décision du 20 décembre
  /// 2026) : pendant [dietBreakDurationDays] jours, les cibles passent au
  /// maintien. Seul le dernier diet break est gardé.
  final DateTime? dietBreakStartDate;

  const UserGoal({
    required this.id,
    required this.userId,
    required this.type,
    this.targetWeight,
    this.targetBodyFatPercentage,
    this.targetBodyFatMeasurementMethod,
    this.targetWeightAchieved = false,
    this.targetBodyFatPercentageAchieved = false,
    this.targetWeightAchievedAt,
    this.targetBodyFatPercentageAchievedAt,
    required this.startDate,
    this.endDate,
    this.calorieAdjustmentPercentage,
    this.proteinGramsPerKg,
    this.fatGramsPerKg,
    this.dietBreakStartDate,
  });

  /// Lendemain du dernier jour du diet break, ou null.
  DateTime? get dietBreakEndDate => dietBreakStartDate == null
      ? null
      : civilDay(
          dietBreakStartDate!,
        ).add(const Duration(days: dietBreakDurationDays));

  /// Vrai si [date] tombe dans le diet break d'une sèche.
  bool isDietBreakDay(DateTime date) {
    if (type != GoalType.cut || dietBreakStartDate == null) return false;
    final day = civilDay(date);
    return !day.isBefore(civilDay(dietBreakStartDate!)) &&
        day.isBefore(dietBreakEndDate!);
  }

  bool _withinPeriod(DateTime value) {
    final day = civilDay(value);
    return !day.isBefore(civilDay(startDate)) &&
        (endDate == null || !day.isAfter(civilDay(endDate!)));
  }

  /// Diagnostic sans exception pour les anciennes lignes de base.
  List<UserGoalValidationIssue> get validationIssues {
    final issues = <UserGoalValidationIssue>[];
    if (id.trim().isEmpty) issues.add(UserGoalValidationIssue.emptyId);
    if (userId.trim().isEmpty) issues.add(UserGoalValidationIssue.emptyUserId);
    if (targetWeight != null &&
        (!targetWeight!.isFinite || targetWeight! <= 0)) {
      issues.add(UserGoalValidationIssue.invalidTargetWeight);
    }
    if (targetBodyFatPercentage != null &&
        (!targetBodyFatPercentage!.isFinite ||
            targetBodyFatPercentage! <= 0 ||
            targetBodyFatPercentage! >= 100)) {
      issues.add(UserGoalValidationIssue.invalidTargetBodyFat);
    }
    if (calorieAdjustmentPercentage != null &&
        !calorieAdjustmentPercentage!.isFinite) {
      issues.add(UserGoalValidationIssue.invalidCalorieAdjustment);
    }
    final protein = proteinGramsPerKg;
    final fat = fatGramsPerKg;
    if ((protein == null) != (fat == null) ||
        (protein != null &&
            !(protein >= proteinRange.min && protein <= proteinRange.max)) ||
        (fat != null && !(fat >= fatRange.min && fat <= fatRange.max))) {
      issues.add(UserGoalValidationIssue.invalidMacroRatios);
    }
    if (targetBodyFatMeasurementMethod != null &&
        normalizeMeasurementMethod(targetBodyFatMeasurementMethod) == null) {
      issues.add(UserGoalValidationIssue.emptyMeasurementMethod);
    }
    if (targetBodyFatPercentage == null &&
        targetBodyFatMeasurementMethod != null) {
      issues.add(UserGoalValidationIssue.methodWithoutBodyFatTarget);
    }
    if (targetWeightAchieved && targetWeight == null) {
      issues.add(UserGoalValidationIssue.weightAchievedWithoutTarget);
    }
    if (targetBodyFatPercentageAchieved && targetBodyFatPercentage == null) {
      issues.add(UserGoalValidationIssue.bodyFatAchievedWithoutTarget);
    }
    if (!targetWeightAchieved && targetWeightAchievedAt != null) {
      issues.add(UserGoalValidationIssue.weightDateWithoutAchievement);
    }
    if (!targetBodyFatPercentageAchieved &&
        targetBodyFatPercentageAchievedAt != null) {
      issues.add(UserGoalValidationIssue.bodyFatDateWithoutAchievement);
    }
    if (endDate != null && civilDay(endDate!).isBefore(civilDay(startDate))) {
      issues.add(UserGoalValidationIssue.endBeforeStart);
    }
    if (targetWeightAchievedAt != null &&
        !_withinPeriod(targetWeightAchievedAt!)) {
      issues.add(UserGoalValidationIssue.weightAchievementOutsidePeriod);
    }
    if (targetBodyFatPercentageAchievedAt != null &&
        !_withinPeriod(targetBodyFatPercentageAchievedAt!)) {
      issues.add(UserGoalValidationIssue.bodyFatAchievementOutsidePeriod);
    }
    return List.unmodifiable(issues);
  }

  bool get isValid => validationIssues.isEmpty;

  void validate() {
    final issues = validationIssues;
    if (issues.isNotEmpty) throw UserGoalValidationException(issues);
  }

  /// Enregistre une atteinte irréversible et idempotente.
  ///
  /// `achievedAt` DOIT être le jour civil `asOf` de l'analyse, pas
  /// DateTime.now(). Le service d'orchestration décide pour la maintenance.
  UserGoal markAchieved({
    bool weight = false,
    bool bodyFat = false,
    required DateTime achievedAt,
  }) {
    if (type == GoalType.maintenance && (weight || bodyFat)) {
      throw StateError('La maintenance ne peut pas être marquée atteinte.');
    }
    final markWeight = weight && !targetWeightAchieved;
    final markBodyFat = bodyFat && !targetBodyFatPercentageAchieved;
    if (!markWeight && !markBodyFat) return this;
    final relevantIssues = validationIssues
        .where(
          (issue) =>
              issue.affectsIdentityOrPeriod ||
              (markWeight && issue.affectsWeight) ||
              (markBodyFat && issue.affectsBodyFat),
        )
        .toList();
    if (relevantIssues.isNotEmpty) {
      throw UserGoalValidationException(relevantIssues);
    }
    if (markWeight && targetWeight == null) {
      throw StateError('Impossible de marquer un poids cible absent.');
    }
    if (markBodyFat && targetBodyFatPercentage == null) {
      throw StateError('Impossible de marquer une masse grasse cible absente.');
    }
    final achievementDay = civilDay(achievedAt);
    if (!_withinPeriod(achievementDay)) {
      throw ArgumentError.value(
        achievedAt,
        'achievedAt',
        'le jour de constatation doit appartenir à la période de l’objectif',
      );
    }
    final result = copyWith(
      targetWeightAchieved: targetWeightAchieved || markWeight,
      targetBodyFatPercentageAchieved:
          targetBodyFatPercentageAchieved || markBodyFat,
      targetWeightAchievedAt: markWeight
          ? SetField<DateTime?>(achievementDay)
          : const KeepField<DateTime?>(),
      targetBodyFatPercentageAchievedAt: markBodyFat
          ? SetField<DateTime?>(achievementDay)
          : const KeepField<DateTime?>(),
    );
    final resultIssues = result.validationIssues
        .where(
          (issue) =>
              issue.affectsIdentityOrPeriod ||
              (markWeight && issue.affectsWeight) ||
              (markBodyFat && issue.affectsBodyFat),
        )
        .toList();
    if (resultIssues.isNotEmpty) {
      throw UserGoalValidationException(resultIssues);
    }
    return result;
  }

  /// Change les cibles. Valide seulement le résultat afin de pouvoir réparer
  /// une cible historiquement invalide.
  ///
  /// Toute vraie modification réinitialise l'atteinte correspondante.
  /// La suppression de la cible de masse grasse supprime aussi sa méthode.
  /// Pour conserver l'ancien historique, clôturer et créer un nouvel objectif.
  UserGoal withUpdatedTargets({
    FieldUpdate<double?> targetWeight = const KeepField<double?>(),
    FieldUpdate<double?> targetBodyFatPercentage = const KeepField<double?>(),
    FieldUpdate<String?> targetBodyFatMeasurementMethod =
        const KeepField<String?>(),
  }) {
    final newWeight = switch (targetWeight) {
      KeepField<double?>() => this.targetWeight,
      SetField<double?>(:final value) => value,
    };
    final newBodyFat = switch (targetBodyFatPercentage) {
      KeepField<double?>() => this.targetBodyFatPercentage,
      SetField<double?>(:final value) => value,
    };
    final requestedMethod = switch (targetBodyFatMeasurementMethod) {
      KeepField<String?>() => this.targetBodyFatMeasurementMethod,
      SetField<String?>(:final value) => value,
    };
    // Ne pas masquer une saisie blanche sous la valeur null.
    if (targetBodyFatMeasurementMethod is SetField<String?> &&
        newBodyFat != null &&
        requestedMethod != null &&
        normalizeMeasurementMethod(requestedMethod) == null) {
      throw ArgumentError.value(
        requestedMethod,
        'targetBodyFatMeasurementMethod',
        'ne doit pas être vide',
      );
    }
    if (targetBodyFatMeasurementMethod is SetField<String?> &&
        newBodyFat == null &&
        requestedMethod != null) {
      throw ArgumentError.value(
        requestedMethod,
        'targetBodyFatMeasurementMethod',
        'impossible de définir une méthode sans cible de masse grasse',
      );
    }
    final newMethod = newBodyFat == null
        ? null
        : normalizeMeasurementMethod(requestedMethod);
    final weightChanged = newWeight != this.targetWeight;
    final bodyFatChanged =
        newBodyFat != this.targetBodyFatPercentage ||
        newMethod !=
            normalizeMeasurementMethod(this.targetBodyFatMeasurementMethod);

    final result = copyWith(
      targetWeight: SetField<double?>(newWeight),
      targetBodyFatPercentage: SetField<double?>(newBodyFat),
      targetBodyFatMeasurementMethod:
          targetBodyFatMeasurementMethod is KeepField<String?> &&
              newBodyFat != null
          ? const KeepField<String?>()
          : SetField<String?>(newMethod),
      targetWeightAchieved: weightChanged ? false : targetWeightAchieved,
      targetBodyFatPercentageAchieved: bodyFatChanged
          ? false
          : targetBodyFatPercentageAchieved,
      targetWeightAchievedAt: weightChanged
          ? const SetField<DateTime?>(null)
          : const KeepField<DateTime?>(),
      targetBodyFatPercentageAchievedAt: bodyFatChanged
          ? const SetField<DateTime?>(null)
          : const KeepField<DateTime?>(),
    );
    result.validate();
    return result;
  }

  /// Répare les anomalies historiques sans effacer une atteinte réelle
  /// lorsqu'une date seule est incohérente.
  ///
  /// - Atteinte sans cible : efface le booléen et la date.
  /// - Date hors période : conserve le booléen et efface la date.
  /// - Date sans atteinte : efface uniquement la date.
  ///
  /// Valide le résultat : une anomalie bloquante indépendante (par exemple
  /// une cible invalide ou endBeforeStart) doit être réparée séparément.
  UserGoal repairHistory() {
    final issues = validationIssues.toSet();
    final clearWeightAchievement = issues.contains(
      UserGoalValidationIssue.weightAchievedWithoutTarget,
    );
    final clearBodyFatAchievement = issues.contains(
      UserGoalValidationIssue.bodyFatAchievedWithoutTarget,
    );
    final clearWeightDate =
        clearWeightAchievement ||
        issues.contains(UserGoalValidationIssue.weightDateWithoutAchievement) ||
        issues.contains(UserGoalValidationIssue.weightAchievementOutsidePeriod);
    final clearBodyFatDate =
        clearBodyFatAchievement ||
        issues.contains(
          UserGoalValidationIssue.bodyFatDateWithoutAchievement,
        ) ||
        issues.contains(
          UserGoalValidationIssue.bodyFatAchievementOutsidePeriod,
        );
    final result = copyWith(
      targetWeightAchieved: clearWeightAchievement
          ? false
          : targetWeightAchieved,
      targetBodyFatPercentageAchieved: clearBodyFatAchievement
          ? false
          : targetBodyFatPercentageAchieved,
      targetWeightAchievedAt: clearWeightDate
          ? const SetField<DateTime?>(null)
          : const KeepField<DateTime?>(),
      targetBodyFatPercentageAchievedAt: clearBodyFatDate
          ? const SetField<DateTime?>(null)
          : const KeepField<DateTime?>(),
    );
    result.validate();
    return result;
  }

  /// Clôture une fois seulement. Une prolongation/réouverture doit être une
  /// opération métier distincte et explicite.
  UserGoal close({required DateTime endDate}) {
    if (this.endDate != null) {
      throw StateError('Cet objectif est déjà clôturé.');
    }
    final result = copyWith(endDate: SetField<DateTime?>(civilDay(endDate)));
    result.validate();
    return result;
  }

  /// Copie technique, sans validation automatique.
  /// Les changements de stratégie et d'identité nécessitent un nouvel objet.
  UserGoal copyWith({
    FieldUpdate<double?> targetWeight = const KeepField<double?>(),
    FieldUpdate<double?> targetBodyFatPercentage = const KeepField<double?>(),
    FieldUpdate<String?> targetBodyFatMeasurementMethod =
        const KeepField<String?>(),
    bool? targetWeightAchieved,
    bool? targetBodyFatPercentageAchieved,
    FieldUpdate<DateTime?> targetWeightAchievedAt =
        const KeepField<DateTime?>(),
    FieldUpdate<DateTime?> targetBodyFatPercentageAchievedAt =
        const KeepField<DateTime?>(),
    FieldUpdate<DateTime?> endDate = const KeepField<DateTime?>(),
    FieldUpdate<double?> calorieAdjustmentPercentage =
        const KeepField<double?>(),
    FieldUpdate<double?> proteinGramsPerKg = const KeepField<double?>(),
    FieldUpdate<double?> fatGramsPerKg = const KeepField<double?>(),
    FieldUpdate<DateTime?> dietBreakStartDate = const KeepField<DateTime?>(),
  }) {
    final requestedMethod = switch (targetBodyFatMeasurementMethod) {
      KeepField<String?>() => this.targetBodyFatMeasurementMethod,
      SetField<String?>(:final value) => value,
    };
    if (targetBodyFatMeasurementMethod is SetField<String?> &&
        requestedMethod != null &&
        normalizeMeasurementMethod(requestedMethod) == null) {
      throw ArgumentError.value(
        requestedMethod,
        'targetBodyFatMeasurementMethod',
        'ne doit pas être vide',
      );
    }
    return UserGoal(
      id: id,
      userId: userId,
      type: type,
      startDate: startDate,
      targetWeight: switch (targetWeight) {
        KeepField<double?>() => this.targetWeight,
        SetField<double?>(:final value) => value,
      },
      targetBodyFatPercentage: switch (targetBodyFatPercentage) {
        KeepField<double?>() => this.targetBodyFatPercentage,
        SetField<double?>(:final value) => value,
      },
      targetBodyFatMeasurementMethod:
          targetBodyFatMeasurementMethod is KeepField<String?>
          ? this.targetBodyFatMeasurementMethod
          : normalizeMeasurementMethod(requestedMethod),
      targetWeightAchieved: targetWeightAchieved ?? this.targetWeightAchieved,
      targetBodyFatPercentageAchieved:
          targetBodyFatPercentageAchieved ??
          this.targetBodyFatPercentageAchieved,
      targetWeightAchievedAt: switch (targetWeightAchievedAt) {
        KeepField<DateTime?>() => this.targetWeightAchievedAt,
        SetField<DateTime?>(:final value) => value,
      },
      targetBodyFatPercentageAchievedAt:
          switch (targetBodyFatPercentageAchievedAt) {
            KeepField<DateTime?>() => this.targetBodyFatPercentageAchievedAt,
            SetField<DateTime?>(:final value) => value,
          },
      endDate: switch (endDate) {
        KeepField<DateTime?>() => this.endDate,
        SetField<DateTime?>(:final value) => value,
      },
      calorieAdjustmentPercentage: switch (calorieAdjustmentPercentage) {
        KeepField<double?>() => this.calorieAdjustmentPercentage,
        SetField<double?>(:final value) => value,
      },
      proteinGramsPerKg: switch (proteinGramsPerKg) {
        KeepField<double?>() => this.proteinGramsPerKg,
        SetField<double?>(:final value) => value,
      },
      fatGramsPerKg: switch (fatGramsPerKg) {
        KeepField<double?>() => this.fatGramsPerKg,
        SetField<double?>(:final value) => value,
      },
      dietBreakStartDate: switch (dietBreakStartDate) {
        KeepField<DateTime?>() => this.dietBreakStartDate,
        SetField<DateTime?>(:final value) => value,
      },
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserGoal &&
          other.id == id &&
          other.userId == userId &&
          other.type == type &&
          other.targetWeight == targetWeight &&
          other.targetBodyFatPercentage == targetBodyFatPercentage &&
          normalizeMeasurementMethod(other.targetBodyFatMeasurementMethod) ==
              normalizeMeasurementMethod(targetBodyFatMeasurementMethod) &&
          other.targetWeightAchieved == targetWeightAchieved &&
          other.targetBodyFatPercentageAchieved ==
              targetBodyFatPercentageAchieved &&
          other.targetWeightAchievedAt == targetWeightAchievedAt &&
          other.targetBodyFatPercentageAchievedAt ==
              targetBodyFatPercentageAchievedAt &&
          other.startDate == startDate &&
          other.endDate == endDate &&
          other.calorieAdjustmentPercentage == calorieAdjustmentPercentage &&
          other.proteinGramsPerKg == proteinGramsPerKg &&
          other.fatGramsPerKg == fatGramsPerKg &&
          other.dietBreakStartDate == dietBreakStartDate;

  @override
  int get hashCode => Object.hashAll([
    id,
    userId,
    type,
    targetWeight,
    targetBodyFatPercentage,
    normalizeMeasurementMethod(targetBodyFatMeasurementMethod),
    targetWeightAchieved,
    targetBodyFatPercentageAchieved,
    targetWeightAchievedAt,
    targetBodyFatPercentageAchievedAt,
    startDate,
    endDate,
    calorieAdjustmentPercentage,
    proteinGramsPerKg,
    fatGramsPerKg,
    dietBreakStartDate,
  ]);

  @override
  String toString() =>
      'UserGoal('
      'id: $id, userId: $userId, type: $type, '
      'targetWeight: $targetWeight, '
      'targetBodyFatPercentage: $targetBodyFatPercentage, '
      'targetBodyFatMeasurementMethod: $targetBodyFatMeasurementMethod, '
      'targetWeightAchieved: $targetWeightAchieved, '
      'targetBodyFatPercentageAchieved: $targetBodyFatPercentageAchieved, '
      'targetWeightAchievedAt: $targetWeightAchievedAt, '
      'targetBodyFatPercentageAchievedAt: $targetBodyFatPercentageAchievedAt, '
      'startDate: $startDate, endDate: $endDate, '
      'calorieAdjustmentPercentage: $calorieAdjustmentPercentage, '
      'proteinGramsPerKg: $proteinGramsPerKg, '
      'fatGramsPerKg: $fatGramsPerKg, '
      'dietBreakStartDate: $dietBreakStartDate)';
}
