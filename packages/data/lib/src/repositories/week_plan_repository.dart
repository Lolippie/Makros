import 'package:drift/drift.dart';
import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

import '../database/converters.dart';
import '../database/makros_database.dart';
import 'repository_support.dart';

/// Semaines planifiées, leurs journées et leurs séances.
class WeekPlanRepository {
  WeekPlanRepository(this._db, {Clock clock = systemClock}) : _clock = clock;

  final MakrosDatabase _db;
  final Clock _clock;

  /// Crée ou remplace une semaine. Journées et séances retirées sont
  /// supprimées logiquement.
  ///
  /// Les dates restent uniques même supprimées (synchronisation) : une
  /// semaine supprimée au même lundi, ou une journée déjà stockée à la même
  /// date, est réutilisée avec son identifiant stocké.
  Future<void> saveWeekPlan(WeekPlan plan) => _db.transaction(() async {
    plan.validate();
    final now = _clock();
    final weekStart = civilDay(plan.weekStart);
    final existing =
        await (_db.select(
          _db.weekPlans,
        )..where((w) => w.id.equals(plan.id))).getSingleOrNull() ??
        await (_db.select(_db.weekPlans)..where(
              (w) =>
                  w.userId.equals(plan.userId) &
                  w.weekStart.equalsValue(weekStart) &
                  w.deletedAt.isNotNull(),
            ))
            .getSingleOrNull();
    if (existing != null && existing.userId != plan.userId) {
      throw ArgumentError('Semaine ${plan.id} d’un autre utilisateur.');
    }
    final planId = existing?.id ?? plan.id;
    await _db
        .into(_db.weekPlans)
        .insertOnConflictUpdate(
          WeekPlansCompanion.insert(
            id: planId,
            userId: plan.userId,
            weekStart: weekStart,
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            deletedAt: const Value(null),
            version: Value((existing?.version ?? 0) + 1),
          ),
        );

    final oldDays = await (_db.select(
      _db.plannedDays,
    )..where((d) => d.weekPlanId.equals(planId))).get();
    // Ligne stockée de chaque journée : la sienne, sinon celle de sa date.
    final stored = {
      for (final day in plan.days)
        day.id:
            oldDays.where((d) => d.id == day.id).firstOrNull ??
            oldDays.where((d) => d.date == civilDay(day.date)).firstOrNull,
    };
    final kept = {for (final row in stored.values) ?row?.id};
    for (final old in oldDays.where((d) => !kept.contains(d.id))) {
      await _softDeleteDay(old.id, now);
    }

    for (final day in plan.days) {
      final previous = stored[day.id];
      final dayId = previous?.id ?? day.id;
      await _db
          .into(_db.plannedDays)
          .insertOnConflictUpdate(
            PlannedDaysCompanion.insert(
              id: dayId,
              weekPlanId: planId,
              date: civilDay(day.date),
              notes: Value(day.notes),
              createdAt: previous?.createdAt ?? now,
              updatedAt: now,
              deletedAt: const Value(null),
              version: Value((previous?.version ?? 0) + 1),
            ),
          );
      await _saveSessions(day, dayId, now);
    }
  });

  Future<void> _saveSessions(
    PlannedActiveDay day,
    String dayId,
    DateTime now,
  ) async {
    final ids = <String>{};
    for (final session in day.sessions) {
      if (!ids.add(session.id)) {
        throw ArgumentError('Séance en double : ${session.id}.');
      }
    }
    await (_db.update(_db.plannedSessions)..where(
          (s) =>
              s.plannedDayId.equals(dayId) &
              s.id.isNotIn(ids) &
              s.deletedAt.isNull(),
        ))
        .write(_sessionDeletion(now));
    for (final (position, session) in day.sessions.indexed) {
      final previous = await (_db.select(
        _db.plannedSessions,
      )..where((s) => s.id.equals(session.id))).getSingleOrNull();
      await _db
          .into(_db.plannedSessions)
          .insertOnConflictUpdate(
            PlannedSessionsCompanion.insert(
              id: session.id,
              plannedDayId: dayId,
              position: position,
              sportType: session.sportType,
              intensity: session.intensity,
              durationMinutes: session.durationMinutes,
              name: Value(session.name),
              notes: Value(session.notes),
              createdAt: previous?.createdAt ?? now,
              updatedAt: now,
              deletedAt: const Value(null),
              version: Value((previous?.version ?? 0) + 1),
            ),
          );
    }
  }

  /// Dernière semaine planifiée qui commence avant le lundi [monday], ou null.
  Future<WeekPlan?> lastWeekBefore(String userId, DateTime monday) async {
    final row =
        await (_db.select(_db.weekPlans)
              ..where(
                (w) =>
                    w.userId.equals(userId) &
                    w.weekStart.isSmallerThanValue(formatCivilDay(monday)) &
                    w.deletedAt.isNull(),
              )
              ..orderBy([(w) => OrderingTerm.desc(w.weekStart)])
              ..limit(1))
            .getSingleOrNull();
    return row == null ? null : weekOf(userId, row.weekStart);
  }

  /// Lundis des semaines planifiées après celle de [monday].
  Future<List<DateTime>> weekStartsAfter(
    String userId,
    DateTime monday,
  ) async => [
    for (final row
        in await (_db.select(_db.weekPlans)..where(
              (w) =>
                  w.userId.equals(userId) &
                  w.weekStart.isBiggerThanValue(formatCivilDay(monday)) &
                  w.deletedAt.isNull(),
            ))
            .get())
      row.weekStart,
  ];

  /// Semaine de l'utilisateur commençant au lundi de [dateInWeek].
  Future<WeekPlan?> weekOf(String userId, DateTime dateInWeek) async {
    final day = civilDay(dateInWeek);
    final monday = day.subtract(Duration(days: day.weekday - DateTime.monday));
    final row =
        await (_db.select(_db.weekPlans)..where(
              (w) =>
                  w.userId.equals(userId) &
                  w.weekStart.equalsValue(monday) &
                  w.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (row == null) return null;

    final dayRows =
        await (_db.select(_db.plannedDays)
              ..where((d) => d.weekPlanId.equals(row.id) & d.deletedAt.isNull())
              ..orderBy([(d) => OrderingTerm(expression: d.date)]))
            .get();
    final sessionRows = dayRows.isEmpty
        ? const <PlannedSessionRow>[]
        : await (_db.select(_db.plannedSessions)
                ..where(
                  (s) =>
                      s.plannedDayId.isIn(dayRows.map((d) => d.id)) &
                      s.deletedAt.isNull(),
                )
                ..orderBy([(s) => OrderingTerm(expression: s.position)]))
              .get();

    return WeekPlan(
      id: row.id,
      userId: row.userId,
      weekStart: row.weekStart,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      days: [
        for (final d in dayRows)
          PlannedActiveDay(
            id: d.id,
            weekPlanId: row.id,
            date: d.date,
            notes: d.notes,
            sessions: [
              for (final s in sessionRows.where((s) => s.plannedDayId == d.id))
                PlannedSession(
                  id: s.id,
                  sportType: s.sportType,
                  intensity: s.intensity,
                  durationMinutes: s.durationMinutes,
                  name: s.name,
                  notes: s.notes,
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _softDeleteDay(String dayId, DateTime now) async {
    await (_db.update(
      _db.plannedDays,
    )..where((d) => d.id.equals(dayId) & d.deletedAt.isNull())).write(
      PlannedDaysCompanion.custom(
        deletedAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.plannedDays.version + const Constant(1),
      ),
    );
    await (_db.update(_db.plannedSessions)
          ..where((s) => s.plannedDayId.equals(dayId) & s.deletedAt.isNull()))
        .write(_sessionDeletion(now));
  }

  Insertable<PlannedSessionRow> _sessionDeletion(DateTime now) =>
      PlannedSessionsCompanion.custom(
        deletedAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.plannedSessions.version + const Constant(1),
      );
}
