import 'package:makros_core/makros_core.dart';

import 'planned_active_day.dart';

/// Semaine planifiée (lundi → dimanche) : les journées avec ou sans séances
/// à partir desquelles le planning calcule les apports de la semaine.
///
/// Seules les journées saisies sont stockées ; une date absente est un jour
/// sans activité prévue.
class WeekPlan {
  final String id;
  final String userId;

  /// Lundi de la semaine (jour civil).
  final DateTime weekStart;
  final List<PlannedActiveDay> days;

  final DateTime createdAt;
  final DateTime updatedAt;

  const WeekPlan({
    required this.id,
    required this.userId,
    required this.weekStart,
    this.days = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  DateTime get weekEnd => civilDay(weekStart).add(const Duration(days: 6));

  List<PlannedActiveDay> get activeDays =>
      days.where((day) => day.hasActivity).toList(growable: false);

  int get sessionCount =>
      days.fold(0, (total, day) => total + day.sessions.length);

  /// Journée saisie pour [date], ou null (jour sans activité prévue).
  PlannedActiveDay? dayAt(DateTime date) {
    final key = civilDay(date);
    for (final day in days) {
      if (civilDay(day.date) == key) return day;
    }
    return null;
  }

  /// Lève [ArgumentError] si la semaine est incohérente : identifiants vides,
  /// début autre qu'un lundi, journée hors semaine, date en double, ou
  /// journée rattachée à une autre semaine.
  void validate() {
    if (id.trim().isEmpty || userId.trim().isEmpty) {
      throw ArgumentError('Identifiant de semaine ou d’utilisateur vide.');
    }
    final start = civilDay(weekStart);
    if (start.weekday != DateTime.monday) {
      throw ArgumentError.value(weekStart, 'weekStart', 'doit être un lundi');
    }
    final seen = <DateTime>{};
    for (final day in days) {
      final date = civilDay(day.date);
      final offset = date.difference(start).inDays;
      if (offset < 0 || offset > 6) {
        throw ArgumentError('Journée ${day.id} hors de la semaine.');
      }
      if (!seen.add(date)) {
        throw ArgumentError('Deux journées pour la même date : $date.');
      }
      if (day.weekPlanId != id) {
        throw ArgumentError('Journée ${day.id} rattachée à une autre semaine.');
      }
    }
  }
}
