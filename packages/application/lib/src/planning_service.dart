import 'package:makros_core/makros_core.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import 'target_service.dart';

/// La semaine de destination a déjà un planning : relancer avec
/// `replace: true` pour le remplacer.
class WeekNotEmptyException implements Exception {
  const WeekNotEmptyException(this.existing);

  final WeekPlan existing;

  @override
  String toString() =>
      'La semaine du ${formatCivilDay(existing.weekStart)} a déjà un '
      'planning (${existing.sessionCount} séance(s)).';
}

/// Semaine copiée et cibles recalculées dans la foulée.
class WeekCopy {
  const WeekCopy({required this.plan, required this.targets});

  final WeekPlan plan;
  final TargetRecalculation targets;
}

/// Planning sportif : copie d'une semaine (NUT-05). Les cibles de la
/// semaine modifiée sont recalculées automatiquement (décision du
/// 20 décembre 2026).
class PlanningService {
  PlanningService({
    required this.weeks,
    required this.targets,
    required this.newId,
    this.clock = systemClock,
  });

  final WeekPlanRepository weeks;
  final TargetService targets;
  final String Function() newId;
  final Clock clock;

  /// Enregistre la semaine habituelle : elle remplace la semaine de [today]
  /// et les semaines déjà planifiées ensuite, puis se répète. Les cibles ne
  /// sont pas recalculées : le recalcul est proposé à l'utilisateur.
  Future<void> saveUsualWeek(
    String userId,
    List<UsualSport> sports, {
    required DateTime today,
  }) async {
    final current = _monday(today);
    for (final monday in [
      current,
      ...await weeks.weekStartsAfter(userId, current),
    ]) {
      final id = (await weeks.weekOf(userId, monday))?.id ?? newId();
      final now = clock();
      await weeks.saveWeekPlan(
        WeekPlan(
          id: id,
          userId: userId,
          weekStart: monday,
          days: usualWeekDays(
            sports,
            weekStart: monday,
            weekPlanId: id,
            newId: newId,
          ),
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
  }

  /// Copie le planning de la semaine de [fromWeek] vers celle de [toWeek]
  /// (n'importe quel jour de chaque semaine). Seuls les jours après [today]
  /// (jour local) sont copiés : les cibles d'aujourd'hui et des jours passés
  /// sont figées, et ces journées de la destination restent intactes.
  /// Des journées déjà planifiées après aujourd'hui sont refusées
  /// ([WeekNotEmptyException]) sauf avec [replace]. Après la copie, les
  /// cibles de la semaine sont recalculées ([TargetService.recalculateWeek]).
  Future<WeekCopy> copyWeek(
    String userId, {
    required DateTime fromWeek,
    required DateTime toWeek,
    required DateTime today,
    bool replace = false,
  }) async {
    final day = civilDay(today);
    final target = _monday(toWeek);
    if (!target.add(const Duration(days: 6)).isAfter(day)) {
      throw ArgumentError('La semaine de destination est terminée.');
    }
    final source = await weeks.weekOf(userId, fromWeek);
    if (source == null) throw StateError('Aucun planning à copier.');
    final existing = await weeks.weekOf(userId, target);
    final upcoming = [
      ...?existing?.days.where((d) => civilDay(d.date).isAfter(day)),
    ];
    if (upcoming.isNotEmpty && !replace) {
      throw WeekNotEmptyException(existing!);
    }

    final copy = copyWeekPlan(
      source,
      toWeekStart: target,
      weekPlanId: existing?.id ?? newId(),
      newId: newId,
      now: clock(),
      onlyAfter: day,
      keptDays: [
        ...?existing?.days.where((d) => !civilDay(d.date).isAfter(day)),
      ],
    );
    if (copy.days.length == (existing?.days.length ?? 0) - upcoming.length) {
      throw StateError('Aucune séance à copier sur les jours restants.');
    }
    await weeks.saveWeekPlan(copy);
    // Relu : une journée à une date déjà stockée garde son identifiant.
    final saved = (await weeks.weekOf(userId, target))!;
    return WeekCopy(
      plan: saved,
      targets: await targets.recalculateWeek(
        userId,
        week: target,
        today: today,
      ),
    );
  }

  static DateTime _monday(DateTime date) {
    final day = civilDay(date);
    return day.subtract(Duration(days: day.weekday - DateTime.monday));
  }
}
