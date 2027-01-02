import 'package:drift/drift.dart';
import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

import '../database/converters.dart';
import '../database/makros_database.dart';
import 'repository_support.dart';

/// Bilan d'un enregistrement de cibles.
class TargetSaveReport {
  const TargetSaveReport({required this.saved, required this.frozen});

  /// Jours dont la cible a été créée ou remplacée.
  final List<DateTime> saved;

  /// Jours ignorés car figés (aujourd'hui déjà enregistré, ou jour passé).
  final List<DateTime> frozen;
}

/// Cibles du jour figées (décision du 3 décembre 2026).
///
/// La règle de gel est appliquée ici, à l'écriture : aucun appelant ne peut
/// modifier la cible d'un jour déjà commencé.
class DailyTargetRepository {
  DailyTargetRepository(this._db, {Clock clock = systemClock}) : _clock = clock;

  final MakrosDatabase _db;
  final Clock _clock;

  /// Enregistre les cibles autorisées par [DailyTargetFreezePolicy].
  /// [today] : jour civil courant de l'utilisateur (son fuseau).
  Future<TargetSaveReport> saveSnapshots(
    List<DailyTargetSnapshot> snapshots, {
    required DateTime today,
  }) => _db.transaction(() async {
    final keys = <String>{};
    for (final s in snapshots) {
      if (!keys.add('${s.userId}|${s.date}')) {
        throw ArgumentError('Deux cibles pour le même jour : ${s.date}.');
      }
    }
    final now = _clock();
    final saved = <DateTime>[];
    final frozen = <DateTime>[];
    for (final s in snapshots) {
      final existing = await _row(s.userId, s.date);
      final writable = DailyTargetFreezePolicy.canWrite(
        date: s.date,
        today: today,
        alreadyExists: existing != null && existing.deletedAt == null,
      );
      if (!writable) {
        frozen.add(s.date);
        continue;
      }
      await _db
          .into(_db.dailyTargetSnapshots)
          .insertOnConflictUpdate(
            DailyTargetSnapshotsCompanion.insert(
              userId: s.userId,
              date: s.date,
              feasibility: s.feasibility,
              caloriesKcal: s.caloriesKcal,
              protein: Value(s.target?.protein),
              carbohydrates: Value(s.target?.carbohydrates),
              fat: Value(s.target?.fat),
              fiber: Value(s.target?.fiber),
              referenceCaloriesKcal: s.referenceCaloriesKcal,
              exerciseCaloriesKcal: s.exerciseCaloriesKcal,
              calculationVersion: s.calculationVersion,
              computedAt: s.computedAt.toUtc(),
              goalId: Value(s.goalId),
              weekPlanId: Value(s.weekPlanId),
              weightKg: Value(s.weightKg),
              createdAt: existing?.createdAt ?? now,
              updatedAt: now,
              deletedAt: const Value(null),
              version: Value((existing?.version ?? 0) + 1),
            ),
          );
      saved.add(s.date);
    }
    return TargetSaveReport(saved: saved, frozen: frozen);
  });

  /// Supprime les cibles après [today] (objectif arrêté). Aujourd'hui et le
  /// passé restent.
  Future<void> deleteAfter(String userId, DateTime today) =>
      (_db.update(_db.dailyTargetSnapshots)..where(
            (t) =>
                t.userId.equals(userId) &
                t.deletedAt.isNull() &
                t.date.isBiggerThanValue(formatCivilDay(today)),
          ))
          .write(
            DailyTargetSnapshotsCompanion.custom(
              deletedAt: Constant(_clock()),
              updatedAt: Constant(_clock()),
              version: _db.dailyTargetSnapshots.version + const Constant(1),
            ),
          );

  Future<DailyTargetSnapshot?> targetOn(String userId, DateTime date) async {
    final row = await _row(userId, civilDay(date));
    return row == null || row.deletedAt != null ? null : _toSnapshot(row);
  }

  /// Cibles entre deux jours civils inclus, dans l'ordre chronologique.
  Future<List<DailyTargetSnapshot>> targetsBetween(
    String userId,
    DateTime from,
    DateTime to,
  ) async {
    final rows =
        await (_db.select(_db.dailyTargetSnapshots)
              ..where(
                (t) =>
                    t.userId.equals(userId) &
                    t.deletedAt.isNull() &
                    t.date.isBetweenValues(
                      formatCivilDay(from),
                      formatCivilDay(to),
                    ),
              )
              ..orderBy([(t) => OrderingTerm(expression: t.date)]))
            .get();
    return rows.map(_toSnapshot).toList(growable: false);
  }

  Future<DailyTargetSnapshotRow?> _row(String userId, DateTime day) =>
      (_db.select(_db.dailyTargetSnapshots)
            ..where((t) => t.userId.equals(userId) & t.date.equalsValue(day)))
          .getSingleOrNull();

  DailyTargetSnapshot _toSnapshot(DailyTargetSnapshotRow row) =>
      DailyTargetSnapshot(
        userId: row.userId,
        date: row.date,
        feasibility: row.feasibility,
        target: row.feasibility == TargetFeasibility.invalid
            ? null
            : Macros(
                calories: row.caloriesKcal,
                protein: row.protein!,
                carbohydrates: row.carbohydrates!,
                fat: row.fat!,
                fiber: row.fiber,
              ),
        caloriesKcal: row.caloriesKcal,
        referenceCaloriesKcal: row.referenceCaloriesKcal,
        exerciseCaloriesKcal: row.exerciseCaloriesKcal,
        calculationVersion: row.calculationVersion,
        computedAt: row.computedAt,
        goalId: row.goalId,
        weekPlanId: row.weekPlanId,
        weightKg: row.weightKg,
      );
}
