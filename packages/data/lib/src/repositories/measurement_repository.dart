import 'package:drift/drift.dart';
import 'package:makros_models/models.dart';

import '../database/makros_database.dart';
import 'repository_support.dart';

/// Pesées et mesures de masse grasse. Les valeurs ne sont pas filtrées ici :
/// les bornes plausibles et les doublons relèvent des services de progression.
class MeasurementRepository {
  MeasurementRepository(this._db, {Clock clock = systemClock}) : _clock = clock;

  final MakrosDatabase _db;
  final Clock _clock;

  Future<void> saveWeight(WeightHistory entry) => _db.transaction(() async {
    if (!entry.weight.isFinite || entry.weight <= 0) {
      throw ArgumentError.value(entry.weight, 'weight');
    }
    final now = _clock();
    final existing = await (_db.select(
      _db.weightEntries,
    )..where((w) => w.id.equals(entry.id))).getSingleOrNull();
    await _db
        .into(_db.weightEntries)
        .insertOnConflictUpdate(
          WeightEntriesCompanion.insert(
            id: entry.id,
            userId: entry.userId,
            weightKg: entry.weight,
            measuredAt: entry.measuredAt.toUtc(),
            notes: Value(entry.notes),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            deletedAt: const Value(null),
            version: Value((existing?.version ?? 0) + 1),
          ),
        );
  });

  Future<void> saveBodyFat(BodyFatHistory entry) => _db.transaction(() async {
    if (!entry.bodyFatPercentage.isFinite ||
        entry.bodyFatPercentage <= 0 ||
        entry.bodyFatPercentage >= 100) {
      throw ArgumentError.value(entry.bodyFatPercentage, 'bodyFatPercentage');
    }
    final now = _clock();
    final existing = await (_db.select(
      _db.bodyFatEntries,
    )..where((b) => b.id.equals(entry.id))).getSingleOrNull();
    await _db
        .into(_db.bodyFatEntries)
        .insertOnConflictUpdate(
          BodyFatEntriesCompanion.insert(
            id: entry.id,
            userId: entry.userId,
            percentage: entry.bodyFatPercentage,
            measuredAt: entry.measuredAt.toUtc(),
            measurementMethod: Value(entry.measurementMethod),
            notes: Value(entry.notes),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            deletedAt: const Value(null),
            version: Value((existing?.version ?? 0) + 1),
          ),
        );
  });

  /// Pesées depuis [since] (incluse), ordre chronologique.
  Future<List<WeightHistory>> weights(String userId, {DateTime? since}) async {
    final query = _db.select(_db.weightEntries)
      ..where((w) => w.userId.equals(userId) & w.deletedAt.isNull())
      ..orderBy([(w) => OrderingTerm(expression: w.measuredAt)]);
    if (since != null) {
      query.where((w) => w.measuredAt.isBiggerOrEqualValue(since.toUtc()));
    }
    return [
      for (final row in await query.get())
        WeightHistory(
          id: row.id,
          userId: row.userId,
          weight: row.weightKg,
          measuredAt: row.measuredAt,
          notes: row.notes,
        ),
    ];
  }

  Future<List<BodyFatHistory>> bodyFat(String userId, {DateTime? since}) async {
    final query = _db.select(_db.bodyFatEntries)
      ..where((b) => b.userId.equals(userId) & b.deletedAt.isNull())
      ..orderBy([(b) => OrderingTerm(expression: b.measuredAt)]);
    if (since != null) {
      query.where((b) => b.measuredAt.isBiggerOrEqualValue(since.toUtc()));
    }
    return [
      for (final row in await query.get())
        BodyFatHistory(
          id: row.id,
          userId: row.userId,
          bodyFatPercentage: row.percentage,
          measuredAt: row.measuredAt,
          measurementMethod: row.measurementMethod,
          notes: row.notes,
        ),
    ];
  }

  Future<void> deleteWeight(String id) async {
    final now = _clock();
    await (_db.update(
      _db.weightEntries,
    )..where((w) => w.id.equals(id) & w.deletedAt.isNull())).write(
      WeightEntriesCompanion.custom(
        deletedAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.weightEntries.version + const Constant(1),
      ),
    );
  }

  Future<void> deleteBodyFat(String id) async {
    final now = _clock();
    await (_db.update(
      _db.bodyFatEntries,
    )..where((b) => b.id.equals(id) & b.deletedAt.isNull())).write(
      BodyFatEntriesCompanion.custom(
        deletedAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.bodyFatEntries.version + const Constant(1),
      ),
    );
  }
}
