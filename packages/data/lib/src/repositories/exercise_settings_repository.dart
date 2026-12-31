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

  /// Noms remplacés : clé de l'ancien nom → nouveau nom.
  Future<Map<String, String>> renames(String userId) async {
    final rows =
        await (_db.select(_db.exerciseSettingsTable)..where(
              (s) =>
                  s.userId.equals(userId) &
                  s.renamedTo.isNotNull() &
                  s.deletedAt.isNull(),
            ))
            .get();
    return {for (final r in rows) r.exerciseKey: r.renamedTo!};
  }

  /// Déplace les réglages de [from] vers [to] (ceux de [to] priment) et
  /// retient le changement de nom pour les prochains imports.
  Future<void> rename(String userId, String from, String to) =>
      _db.transaction(() async {
        final source = await stored(userId, from);
        final target = await stored(userId, to);
        final fromKey = source.exerciseKey;
        final toKey = target.exerciseKey;
        final merged = ExerciseSettings(
          userId: userId,
          exercise: to,
          restSeconds: target.restSeconds,
          bestPeriodDays: target.bestPeriodDays,
          metric: target.metric,
        ).inheriting(source);
        final hasSettings =
            merged.restSeconds != null ||
            merged.bestPeriodDays != null ||
            merged.metric != null;
        if (hasSettings) await save(merged);
        if (fromKey == toKey) return;
        // Le nouveau nom est de nouveau utilisé ; les anciens noms qui
        // menaient à [from] mènent à [to].
        for (final MapEntry(:key, :value) in (await renames(userId)).entries) {
          if (key == toKey) {
            await _setRenamedTo(userId, key, null);
          } else if (exerciseKeyOf(value) == fromKey) {
            await _setRenamedTo(userId, key, merged.exercise);
          }
        }
        await save(ExerciseSettings(userId: userId, exercise: source.exercise));
        await _setRenamedTo(userId, fromKey, merged.exercise);
      });

  /// Oublie le remplacement de [exercise] : les prochains imports gardent
  /// ce nom. Les séances déjà renommées ne changent pas.
  Future<void> forgetRename(String userId, String exercise) =>
      _setRenamedTo(userId, exerciseKeyOf(exercise), null);

  Future<void> _setRenamedTo(String userId, String key, String? name) =>
      (_db.update(_db.exerciseSettingsTable)
            ..where((s) => s.userId.equals(userId) & s.exerciseKey.equals(key)))
          .write(
            ExerciseSettingsTableCompanion.custom(
              renamedTo: Variable(name),
              updatedAt: Variable(_clock()),
              version: _db.exerciseSettingsTable.version + const Constant(1),
            ),
          );

  /// Efface les réglages de [exercise] (généraux si null). Un changement de
  /// nom retenu est conservé.
  Future<void> reset(String userId, [String? exercise]) async {
    final now = _clock();
    final empty = ExerciseSettings(userId: userId, exercise: exercise);
    final key = empty.exerciseKey;
    if ((await _row(userId, key))?.renamedTo != null) return save(empty);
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
