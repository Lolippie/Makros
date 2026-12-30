import 'package:drift/drift.dart';
import 'package:makros_models/models.dart';

import '../database/makros_database.dart';
import 'repository_support.dart';

/// Réglages du suivi des charges, généraux et par exercice.
class ExerciseSettingsRepository {
  ExerciseSettingsRepository(this._db, {Clock clock = systemClock})
    : _clock = clock;

  final MakrosDatabase _db;
  final Clock _clock;

  /// Crée ou remplace les réglages généraux ou d'un exercice.
  Future<void> save(ExerciseSettings settings) => _db.transaction(() async {
    final now = _clock();
    final existing = await _row(settings.userId, settings.exerciseKey);
    await _db
        .into(_db.exerciseSettingsTable)
        .insertOnConflictUpdate(
          ExerciseSettingsTableCompanion.insert(
            userId: settings.userId,
            exerciseKey: settings.exerciseKey,
            exercise: Value(settings.exercise),
            restSeconds: Value(settings.restSeconds),
            bestPeriodDays: Value(settings.bestPeriodDays),
            metric: Value(settings.metric),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            deletedAt: const Value(null),
            version: Value((existing?.version ?? 0) + 1),
          ),
        );
  });

  /// Réglages propres à [exercise] (généraux si null), sans héritage ; vides
  /// si rien n'est enregistré. À utiliser pour l'écran de réglages.
  Future<ExerciseSettings> stored(String userId, [String? exercise]) async {
    final empty = ExerciseSettings(userId: userId, exercise: exercise);
    final row = await _row(userId, empty.exerciseKey);
    if (row == null || row.deletedAt != null) return empty;
    return ExerciseSettings(
      userId: row.userId,
      exercise: row.exercise,
      restSeconds: row.restSeconds,
      bestPeriodDays: row.bestPeriodDays,
      metric: row.metric,
    );
  }

  /// Réglages appliqués à [exercise] : les siens, sinon les généraux.
  Future<ExerciseSettings> effective(String userId, String exercise) async =>
      (await stored(userId, exercise)).inheriting(await stored(userId));

  /// Efface les réglages de [exercise] (généraux si null).
  Future<void> reset(String userId, [String? exercise]) async {
    final now = _clock();
    final key = ExerciseSettings(
      userId: userId,
      exercise: exercise,
    ).exerciseKey;
    await (_db.update(_db.exerciseSettingsTable)..where(
          (s) =>
              s.userId.equals(userId) &
              s.exerciseKey.equals(key) &
              s.deletedAt.isNull(),
        ))
        .write(
          ExerciseSettingsTableCompanion.custom(
            deletedAt: Constant(now),
            updatedAt: Constant(now),
            version: _db.exerciseSettingsTable.version + const Constant(1),
          ),
        );
  }

  Future<ExerciseSettingsRow?> _row(String userId, String key) =>
      (_db.select(_db.exerciseSettingsTable)
            ..where((s) => s.userId.equals(userId) & s.exerciseKey.equals(key)))
          .getSingleOrNull();
}
