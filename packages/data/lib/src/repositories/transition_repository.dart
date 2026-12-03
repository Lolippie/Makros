import 'package:drift/drift.dart';
import 'package:makros_models/models.dart';

import '../database/makros_database.dart';
import 'repository_support.dart';

/// Transitions caloriques progressives d'un objectif.
class TransitionRepository {
  TransitionRepository(this._db, {Clock clock = systemClock}) : _clock = clock;

  final MakrosDatabase _db;
  final Clock _clock;

  Future<void> saveTransition(NutritionTransition t) =>
      _db.transaction(() async {
        final now = _clock();
        final existing = await (_db.select(
          _db.nutritionTransitions,
        )..where((r) => r.id.equals(t.id))).getSingleOrNull();
        await _db
            .into(_db.nutritionTransitions)
            .insertOnConflictUpdate(
              NutritionTransitionsCompanion.insert(
                id: t.id,
                userGoalId: t.userGoalId,
                startingCalories: t.startingCalories,
                targetCalories: t.targetCalories,
                stepCalories: t.stepCalories,
                stepDurationDays: t.stepDurationDays,
                startDate: t.startDate,
                status: t.status,
                completedAt: Value(t.completedAt),
                cancelledAt: Value(t.cancelledAt),
                createdAt: existing?.createdAt ?? now,
                updatedAt: now,
                deletedAt: const Value(null),
                version: Value((existing?.version ?? 0) + 1),
              ),
            );
      });

  /// Transitions non supprimées d'un objectif, de la plus récente à la plus
  /// ancienne.
  Future<List<NutritionTransition>> forGoal(String userGoalId) async {
    final rows =
        await (_db.select(_db.nutritionTransitions)
              ..where(
                (t) => t.userGoalId.equals(userGoalId) & t.deletedAt.isNull(),
              )
              ..orderBy([
                (t) => OrderingTerm(
                  expression: t.startDate,
                  mode: OrderingMode.desc,
                ),
              ]))
            .get();
    return [
      for (final r in rows)
        NutritionTransition(
          id: r.id,
          userGoalId: r.userGoalId,
          startingCalories: r.startingCalories,
          targetCalories: r.targetCalories,
          stepCalories: r.stepCalories,
          stepDurationDays: r.stepDurationDays,
          startDate: r.startDate,
          status: r.status,
          completedAt: r.completedAt,
          cancelledAt: r.cancelledAt,
        ),
    ];
  }
}
