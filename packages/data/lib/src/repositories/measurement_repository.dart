import 'package:drift/drift.dart';
import 'package:makros_models/models.dart';

import '../database/makros_database.dart';
import 'repository_support.dart';

/// Pesées, masse grasse, masse musculaire et mensurations. Les valeurs ne sont pas filtrées ici :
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

  /// Masse musculaire (BODY-03) : valeur et unité telles que saisies.
  Future<void> saveMuscleMass(MuscleMassHistory entry) =>
      _db.transaction(() async {
        final now = _clock();
        final existing = await (_db.select(
          _db.muscleMassEntries,
        )..where((m) => m.id.equals(entry.id))).getSingleOrNull();
        if (existing != null && existing.userId != entry.userId) {
          throw ArgumentError('Mesure ${entry.id} d’un autre profil.');
        }
        await _db
            .into(_db.muscleMassEntries)
            .insertOnConflictUpdate(
              MuscleMassEntriesCompanion.insert(
                id: entry.id,
                userId: entry.userId,
                value: entry.value,
                unit: Value(entry.unit),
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

  Future<List<MuscleMassHistory>> muscleMass(
    String userId, {
    DateTime? since,
  }) async {
    final query = _db.select(_db.muscleMassEntries)
      ..where((m) => m.userId.equals(userId) & m.deletedAt.isNull())
      ..orderBy([(m) => OrderingTerm(expression: m.measuredAt)]);
    if (since != null) {
      query.where((m) => m.measuredAt.isBiggerOrEqualValue(since.toUtc()));
    }
    return [
      for (final row in await query.get())
        MuscleMassHistory(
          id: row.id,
          userId: row.userId,
          value: row.value,
          unit: row.unit,
          measuredAt: row.measuredAt,
          measurementMethod: row.measurementMethod,
          notes: row.notes,
        ),
    ];
  }

  Future<void> deleteMuscleMass(String id) async {
    final now = _clock();
    await (_db.update(
      _db.muscleMassEntries,
    )..where((m) => m.id.equals(id) & m.deletedAt.isNull())).write(
      MuscleMassEntriesCompanion.custom(
        deletedAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.muscleMassEntries.version + const Constant(1),
      ),
    );
  }

  /// Mensurations (BODY-08).
  Future<void> saveBodyMeasurement(BodyMeasurement entry) =>
      _db.transaction(() async {
        final now = _clock();
        final existing = await (_db.select(
          _db.bodyMeasurements,
        )..where((b) => b.id.equals(entry.id))).getSingleOrNull();
        if (existing != null && existing.userId != entry.userId) {
          throw ArgumentError('Mesure ${entry.id} d’un autre profil.');
        }
        await _db
            .into(_db.bodyMeasurements)
            .insertOnConflictUpdate(
              BodyMeasurementsCompanion.insert(
                id: entry.id,
                userId: entry.userId,
                type: entry.type,
                centimeters: entry.centimeters,
                measuredAt: entry.measuredAt.toUtc(),
                notes: Value(entry.notes),
                createdAt: existing?.createdAt ?? now,
                updatedAt: now,
                deletedAt: const Value(null),
                version: Value((existing?.version ?? 0) + 1),
              ),
            );
      });

  /// Mensurations, ordre chronologique ; [type] pour un seul tour.
  Future<List<BodyMeasurement>> bodyMeasurements(
    String userId, {
    BodyMeasurementType? type,
    DateTime? since,
  }) async {
    final query = _db.select(_db.bodyMeasurements)
      ..where((b) => b.userId.equals(userId) & b.deletedAt.isNull())
      ..orderBy([(b) => OrderingTerm(expression: b.measuredAt)]);
    if (type != null) query.where((b) => b.type.equalsValue(type));
    if (since != null) {
      query.where((b) => b.measuredAt.isBiggerOrEqualValue(since.toUtc()));
    }
    return [
      for (final row in await query.get())
        BodyMeasurement(
          id: row.id,
          userId: row.userId,
          type: row.type,
          centimeters: row.centimeters,
          measuredAt: row.measuredAt,
          notes: row.notes,
        ),
    ];
  }

  Future<void> deleteBodyMeasurement(String id) async {
    final now = _clock();
    await (_db.update(
      _db.bodyMeasurements,
    )..where((b) => b.id.equals(id) & b.deletedAt.isNull())).write(
      BodyMeasurementsCompanion.custom(
        deletedAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.bodyMeasurements.version + const Constant(1),
      ),
    );
  }
}
