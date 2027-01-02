import 'package:makros_core/makros_core.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import 'planning_service.dart';
import 'target_service.dart';

/// Objectif refusé par un garde-fou de santé.
class UnsafeGoalException implements Exception {
  const UnsafeGoalException(this.reason);

  /// [WeightLossBlock] ou [TargetWeightIssue].
  final Enum reason;

  @override
  String toString() => 'UnsafeGoalException(${reason.name})';
}

/// Suite d'une modification du profil, de la pesée ou du sport.
sealed class ProfileEdit {
  const ProfileEdit();
}

/// Enregistré, sans effet notable sur la cible.
class ProfileSaved extends ProfileEdit {
  const ProfileSaved();
}

/// Moins de 18 ans : l'objectif est arrêté.
class ProfileUnderage extends ProfileEdit {
  const ProfileUnderage();
}

/// La perte de gras n'est plus possible : objectif passé au maintien.
class WeightLossStopped extends ProfileEdit {
  const WeightLossStopped(this.block);

  final WeightLossBlock block;
}

/// Recalcul à proposer, jamais imposé.
class RecalculationSuggested extends ProfileEdit {
  const RecalculationSuggested({
    required this.currentKcal,
    required this.newKcal,
    required this.keptUntil,
  });

  /// Calories par jour en moyenne.
  final double currentKcal;
  final double newKcal;

  /// Dernier jour déjà calculé : sans recalcul, la cible reste la même
  /// jusque-là.
  final DateTime keptUntil;
}

/// Création, changement et arrêt d'un objectif, et modifications du profil
/// (décisions du 2 janvier 2027). Aujourd'hui ne change jamais : tout
/// s'applique dès demain.
class GoalService {
  GoalService({
    required this.targets,
    required this.planning,
    required this.newId,
  });

  final TargetService targets;
  final PlanningService planning;
  final String Function() newId;

  /// Écart (kcal) à partir duquel un recalcul est proposé.
  static const suggestionThresholdKcal = 10.0;

  /// Objectif sans date de fin, ou null.
  Future<UserGoal?> current(String userId, DateTime today) async =>
      (await targets.profiles.activeGoal(userId, civilDay(today)))?.value;

  /// Enregistre [goal] à la place de l'objectif en cours, avec le profil, la
  /// pesée et le sport saisis, puis calcule les cibles. [transition] : par
  /// paliers. [UnsafeGoalException] si un garde-fou refuse.
  Future<TargetRecalculation> setGoal(
    UserGoal goal, {
    required UserProfile profile,
    required DateTime today,
    double? weightKg,
    List<UsualSport>? sport,
    NutritionTransition? transition,
  }) async {
    final day = civilDay(today);
    final userId = goal.userId;
    goal.validate();
    final weight =
        weightKg ??
        (await targets.measurements.weights(userId)).lastOrNull?.weight;
    if (weight == null) throw ArgumentError('Aucune pesée.');
    final unsafe =
        (goal.type == GoalType.cut ? weightLossBlock(profile, weight) : null) ??
        targetWeightIssue(
          type: goal.type,
          targetWeightKg: goal.targetWeight,
          weightKg: weight,
          heightCm: profile.height,
        );
    if (unsafe != null) throw UnsafeGoalException(unsafe);

    await targets.profiles.saveProfile(profile);
    if (weightKg != null) await _weigh(userId, weightKg, day);
    if (sport != null) {
      await planning.saveUsualWeek(userId, sport, today: day);
    }
    await targets.profiles.createGoal(goal);
    await _end(userId, day, except: goal.id);
    return transition == null
        ? targets.recalculate(userId, today: day)
        : targets.startTransition(userId, transition, today: day);
  }

  /// Paliers de [currentKcal] à [newKcal], le premier dès demain. Null sous
  /// [transitionThresholdKcal] d'écart.
  NutritionTransition? steps({
    required String goalId,
    required double currentKcal,
    required double newKcal,
    required DateTime today,
  }) {
    final gap = newKcal - currentKcal;
    if (gap.abs() < transitionThresholdKcal) return null;
    return NutritionTransition(
      id: newId(),
      userGoalId: goalId,
      startingCalories: currentKcal + gap.sign * transitionStepCalories,
      targetCalories: newKcal,
      stepCalories: transitionStepCalories,
      stepDurationDays: transitionStepDays,
      startDate: civilDay(today).add(const Duration(days: 1)),
    );
  }

  /// Arrête l'objectif : plus de cible à partir de demain. Repas, pesées,
  /// profil et sport restent.
  Future<void> stop(String userId, {required DateTime today}) async {
    final day = civilDay(today);
    await _end(userId, day);
    await targets.targets.deleteAfter(userId, day);
  }

  /// Protéines et lipides choisis (g par kilo), ou null pour revenir aux
  /// valeurs conseillées. S'applique dès demain.
  Future<void> setMacros(
    String userId,
    ({double protein, double fat})? macros, {
    required DateTime today,
  }) async {
    final day = civilDay(today);
    final goal = await targets.profiles.activeGoal(userId, day);
    if (goal == null) throw StateError('Aucun objectif en cours.');
    await targets.profiles.updateGoal(
      goal.value.copyWith(
        proteinGramsPerKg: SetField<double?>(macros?.protein),
        fatGramsPerKg: SetField<double?>(macros?.fat),
      ),
      expectedVersion: goal.version,
    );
    await targets.recalculate(userId, today: day);
  }

  /// Cible variable selon le sport, ou égale chaque jour. S'applique dès
  /// demain, même total sur la semaine.
  Future<void> setVariesWithSport(
    UserProfile profile, {
    required bool varies,
    required DateTime today,
  }) async {
    await targets.profiles.saveProfile(
      profile.copyWith(variesWithSport: varies),
    );
    await targets.recalculate(profile.userId, today: today);
  }

  /// Enregistre ce qui a changé, puis dit ce que cela implique.
  Future<ProfileEdit> edit(
    String userId, {
    required DateTime today,
    UserProfile? profile,
    double? weightKg,
    List<UsualSport>? sport,
  }) async {
    final day = civilDay(today);
    if (profile != null) await targets.profiles.saveProfile(profile);
    if (weightKg != null) await _weigh(userId, weightKg, day);
    if (sport != null) {
      await planning.saveUsualWeek(userId, sport, today: day);
    }
    final saved = await targets.profiles.profile(userId);
    final goal = await current(userId, day);
    if (saved == null || goal == null) return const ProfileSaved();
    if (ageOn(saved.birthDate, day) <
        targets.planner.calculator.config.minimumAdultAge) {
      await stop(userId, today: day);
      return const ProfileUnderage();
    }
    final preview = (await targets.previewer(
      userId,
      today: day,
    )).preview(profile: saved, goal: goal);
    if (preview.calculation.deficitBlocked) {
      await setGoal(
        UserGoal(
          id: newId(),
          userId: userId,
          type: GoalType.maintenance,
          startDate: day,
        ),
        profile: saved,
        today: day,
      );
      return WeightLossStopped(weightLossBlock(saved, preview.weightKg)!);
    }
    final tomorrow = day.add(const Duration(days: 1));
    final known = await targets.targets.targetsBetween(
      userId,
      tomorrow,
      tomorrow.add(const Duration(days: 13)),
    );
    final now = known.firstOrNull;
    if (now == null ||
        (preview.averageKcal - now.referenceCaloriesKcal).abs() <
            suggestionThresholdKcal) {
      return const ProfileSaved();
    }
    return RecalculationSuggested(
      currentKcal: now.referenceCaloriesKcal,
      newKcal: preview.averageKcal,
      keptUntil: known.last.date,
    );
  }

  Future<void> _weigh(String userId, double kg, DateTime day) async {
    final repository = targets.measurements;
    await repository.saveWeight(
      withWeighIn(
        await repository.weights(userId),
        kg,
        userId: userId,
        day: day,
        newId: newId,
      ).entry,
    );
  }

  /// Termine hier les objectifs en cours ; ceux commencés aujourd'hui sont
  /// supprimés.
  Future<void> _end(String userId, DateTime day, {String? except}) async {
    final yesterday = day.subtract(const Duration(days: 1));
    for (final Versioned(value: goal, :version) in await targets.profiles.goals(
      userId,
    )) {
      final end = goal.endDate;
      if (goal.id == except || (end != null && end.isBefore(day))) continue;
      if (civilDay(goal.startDate).isBefore(day)) {
        await targets.profiles.updateGoal(
          goal
              .copyWith(endDate: SetField<DateTime?>(yesterday))
              .repairHistory(),
          expectedVersion: version,
        );
      } else {
        await targets.profiles.deleteGoal(goal.id);
      }
    }
  }
}

/// Âge en années révolues au jour [day].
int ageOn(DateTime birthDate, DateTime day) {
  final before =
      day.month < birthDate.month ||
      (day.month == birthDate.month && day.day < birthDate.day);
  return day.year - birthDate.year - (before ? 1 : 0);
}
