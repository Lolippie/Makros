import 'package:makros_core/makros_core.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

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

/// Planning sportif : copie d'une semaine (NUT-05).
class PlanningService {
  PlanningService({
    required this.weeks,
    required this.newId,
    this.clock = systemClock,
  });

  final WeekPlanRepository weeks;
  final String Function() newId;
  final Clock clock;

  /// Copie le planning de la semaine de [fromWeek] vers celle de [toWeek]
  /// (n'importe quel jour de chaque semaine). La destination ne doit pas
  /// avoir commencé ([today], jour local) : les cibles des jours passés et
  /// d'aujourd'hui sont figées. Après la copie, les cibles des jours
  /// concernés sont à recalculer par la planification.
  Future<WeekPlan> copyWeek(
    String userId, {
    required DateTime fromWeek,
    required DateTime toWeek,
    required DateTime today,
    bool replace = false,
  }) async {
    final target = _monday(toWeek);
    if (!target.isAfter(civilDay(today))) {
      throw ArgumentError('La semaine de destination a déjà commencé.');
    }
    final source = await weeks.weekOf(userId, fromWeek);
    if (source == null) throw StateError('Aucun planning à copier.');
    final existing = await weeks.weekOf(userId, target);
    if (existing != null && !replace) throw WeekNotEmptyException(existing);

    final copy = copyWeekPlan(
      source,
      toWeekStart: target,
      weekPlanId: existing?.id ?? newId(),
      newId: newId,
      now: clock(),
    );
    await weeks.saveWeekPlan(copy);
    // Relu : une journée à une date déjà stockée garde son identifiant.
    return (await weeks.weekOf(userId, target))!;
  }

  static DateTime _monday(DateTime date) {
    final day = civilDay(date);
    return day.subtract(Duration(days: day.weekday - DateTime.monday));
  }
}
