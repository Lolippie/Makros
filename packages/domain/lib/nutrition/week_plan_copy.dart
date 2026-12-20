import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

/// Copie du planning sportif d'une semaine (NUT-05, décisions du
/// 20 décembre 2026) : mêmes séances, même jour de la semaine, nouveaux
/// identifiants. Les cibles par jour ne sont pas copiées : elles se
/// recalculent avec la planification.
///
/// [weekPlanId] : identifiant de la semaine de destination (celui de la
/// semaine existante si on la complète ou la remplace).
/// [onlyAfter] : seuls les jours strictement après cette date sont copiés
/// (aujourd'hui et les jours passés ont des cibles figées).
/// [keptDays] : journées de la destination conservées telles quelles.
WeekPlan copyWeekPlan(
  WeekPlan source, {
  required DateTime toWeekStart,
  required String weekPlanId,
  required String Function() newId,
  required DateTime now,
  DateTime? onlyAfter,
  List<PlannedActiveDay> keptDays = const [],
}) {
  final from = civilDay(source.weekStart);
  final to = civilDay(toWeekStart);
  if (to.weekday != DateTime.monday) {
    throw ArgumentError.value(toWeekStart, 'toWeekStart', 'doit être un lundi');
  }
  if (to == from) throw ArgumentError('Semaine copiée sur elle-même.');
  final shift = to.difference(from);
  final limit = onlyAfter == null ? null : civilDay(onlyAfter);
  final copy = WeekPlan(
    id: weekPlanId,
    userId: source.userId,
    weekStart: to,
    days: [
      for (final day in keptDays)
        PlannedActiveDay(
          id: day.id,
          weekPlanId: weekPlanId,
          date: day.date,
          targetMacros: day.targetMacros,
          notes: day.notes,
          sessions: day.sessions,
        ),
      for (final day in source.days)
        if (limit == null || civilDay(day.date).add(shift).isAfter(limit))
          PlannedActiveDay(
            id: newId(),
            weekPlanId: weekPlanId,
            date: civilDay(day.date).add(shift),
            notes: day.notes,
            sessions: [
              for (final s in day.sessions)
                PlannedSession(
                  id: newId(),
                  sportType: s.sportType,
                  intensity: s.intensity,
                  durationMinutes: s.durationMinutes,
                  name: s.name,
                  notes: s.notes,
                ),
            ],
          ),
    ]..sort((a, b) => a.date.compareTo(b.date)),
    createdAt: now,
    updatedAt: now,
  )..validate();
  return copy;
}
