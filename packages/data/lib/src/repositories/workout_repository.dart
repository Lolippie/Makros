import 'package:drift/drift.dart';
import 'package:makros_models/models.dart';

import '../database/converters.dart';
import '../database/makros_database.dart';
import 'repository_support.dart';

/// Séances de musculation réalisées et leurs séries (suivi des charges).
class WorkoutRepository {
  WorkoutRepository(this._db, {Clock clock = systemClock}) : _clock = clock;

  final MakrosDatabase _db;
  final Clock _clock;

  /// Exécute [action] d'un seul tenant : une autre écriture attend la fin.
  /// Indispensable pour lire une séance, la modifier puis l'enregistrer.
  Future<T> atomically<T>(Future<T> Function() action) =>
      _db.transaction(action);

  /// Renomme [from] en [to] dans toutes les séances de [userId], sans tenir
  /// compte de la casse. Renvoie le nombre de séries modifiées.
  Future<int> renameExercise(String userId, String from, String to) =>
      _db.transaction(() async {
        final now = _clock();
        final key = exerciseKeyOf(from);
        final query =
            _db.select(_db.workoutSets).join([
              innerJoin(
                _db.workouts,
                _db.workouts.id.equalsExp(_db.workoutSets.workoutId),
                useColumns: false,
              ),
            ])..where(
              _db.workouts.userId.equals(userId) &
                  _db.workoutSets.deletedAt.isNull(),
            );
        // Comparaison en Dart : SQLite ne met pas les accents en minuscules.
        final ids = [
          for (final row in await query.get())
            if (row.readTable(_db.workoutSets) case final set
                when exerciseKeyOf(set.exercise) == key && set.exercise != to)
              set.id,
        ];
        for (final id in ids) {
          await (_db.update(
            _db.workoutSets,
          )..where((s) => s.id.equals(id))).write(
            WorkoutSetsCompanion.custom(
              exercise: Constant(to),
              updatedAt: Constant(now),
              version: _db.workoutSets.version + const Constant(1),
            ),
          );
        }
        return ids.length;
      });

  /// Crée ou remplace une séance et ses séries ; une série retirée est
  /// supprimée.
  Future<void> saveWorkout(Workout workout) => _db.transaction(() async {
    final now = _clock();
    final existing = await _workoutRow(workout.id);
    if (existing != null && existing.userId != workout.userId) {
      throw ArgumentError(
        'La séance ${workout.id} appartient à un autre '
        'profil.',
      );
    }
    await _db
        .into(_db.workouts)
        .insertOnConflictUpdate(
          WorkoutsCompanion.insert(
            id: workout.id,
            userId: workout.userId,
            date: workout.date,
            plannedSessionId: Value(workout.plannedSessionId),
            name: Value(workout.name),
            notes: Value(workout.notes),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            deletedAt: const Value(null),
            version: Value((existing?.version ?? 0) + 1),
          ),
        );

    final ids = {for (final s in workout.sets) s.id};
    await (_db.update(_db.workoutSets)..where(
          (s) =>
              s.workoutId.equals(workout.id) &
              s.id.isNotIn(ids) &
              s.deletedAt.isNull(),
        ))
        .write(_setDeletion(now));

    for (final (position, set) in workout.sets.indexed) {
      final previous = await (_db.select(
        _db.workoutSets,
      )..where((s) => s.id.equals(set.id))).getSingleOrNull();
      if (previous != null && previous.workoutId != workout.id) {
        throw ArgumentError('Série ${set.id} d’une autre séance.');
      }
      await _db
          .into(_db.workoutSets)
          .insertOnConflictUpdate(
            WorkoutSetsCompanion.insert(
              id: set.id,
              workoutId: workout.id,
              position: position,
              exercise: set.exercise,
              reps: set.reps,
              weightKg: set.weightKg,
              rpe: Value(set.rpe),
              createdAt: previous?.createdAt ?? now,
              updatedAt: now,
              deletedAt: const Value(null),
              version: Value((previous?.version ?? 0) + 1),
            ),
          );
    }
  });

  /// Séances actives de [userId], de la plus récente à la plus ancienne ;
  /// bornes facultatives (jours civils inclus).
  Future<List<Workout>> workouts(
    String userId, {
    DateTime? from,
    DateTime? to,
  }) async {
    // Jours civils au format AAAA-MM-JJ : l'ordre du texte est celui des
    // dates, le filtre passe par l'index (user_id, date).
    final query = _db.select(_db.workouts)
      ..where((w) {
        var filter = w.userId.equals(userId) & w.deletedAt.isNull();
        if (from != null) {
          filter = filter & w.date.isBiggerOrEqualValue(formatCivilDay(from));
        }
        if (to != null) {
          filter = filter & w.date.isSmallerOrEqualValue(formatCivilDay(to));
        }
        return filter;
      })
      ..orderBy([
        (w) => OrderingTerm(expression: w.date, mode: OrderingMode.desc),
        (w) => OrderingTerm(expression: w.createdAt, mode: OrderingMode.desc),
      ]);
    return _withSets(await query.get());
  }

  /// Séance active [workoutId] de [userId], ou null.
  Future<Workout?> workout(String userId, String workoutId) async {
    final row =
        await (_db.select(_db.workouts)..where(
              (w) =>
                  w.id.equals(workoutId) &
                  w.userId.equals(userId) &
                  w.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (row == null) return null;
    return (await _withSets([row])).single;
  }

  Future<List<Workout>> _withSets(List<WorkoutRow> rows) async {
    if (rows.isEmpty) return const [];
    final sets =
        await (_db.select(_db.workoutSets)
              ..where(
                (s) =>
                    s.workoutId.isIn(rows.map((r) => r.id)) &
                    s.deletedAt.isNull(),
              )
              ..orderBy([(s) => OrderingTerm(expression: s.position)]))
            .get();
    final byWorkout = <String, List<WorkoutSet>>{};
    for (final s in sets) {
      byWorkout
          .putIfAbsent(s.workoutId, () => [])
          .add(
            WorkoutSet(
              id: s.id,
              workoutId: s.workoutId,
              exercise: s.exercise,
              reps: s.reps,
              weightKg: s.weightKg,
              rpe: s.rpe,
            ),
          );
    }
    return [
      for (final r in rows)
        Workout(
          id: r.id,
          userId: r.userId,
          date: r.date,
          plannedSessionId: r.plannedSessionId,
          name: r.name,
          notes: r.notes,
          sets: byWorkout[r.id] ?? const [],
          createdAt: r.createdAt,
          updatedAt: r.updatedAt,
        ),
    ];
  }

  /// Suppression logique d'une séance et de ses séries.
  Future<void> deleteWorkout(String workoutId) => _db.transaction(() async {
    final now = _clock();
    await (_db.update(
      _db.workouts,
    )..where((w) => w.id.equals(workoutId) & w.deletedAt.isNull())).write(
      WorkoutsCompanion.custom(
        deletedAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.workouts.version + const Constant(1),
      ),
    );
    await (_db.update(_db.workoutSets)
          ..where((s) => s.workoutId.equals(workoutId) & s.deletedAt.isNull()))
        .write(_setDeletion(now));
  });

  Future<WorkoutRow?> _workoutRow(String id) => (_db.select(
    _db.workouts,
  )..where((w) => w.id.equals(id))).getSingleOrNull();

  Insertable<WorkoutSetRow> _setDeletion(DateTime now) =>
      WorkoutSetsCompanion.custom(
        deletedAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.workoutSets.version + const Constant(1),
      );
}
