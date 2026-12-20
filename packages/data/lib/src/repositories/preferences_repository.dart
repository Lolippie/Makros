import 'package:drift/drift.dart';
import 'package:makros_models/models.dart';

import '../database/makros_database.dart';
import 'repository_support.dart';

/// Préférences alimentaires (USR-04), une ligne par utilisateur.
class PreferencesRepository {
  PreferencesRepository(this._db, {Clock clock = systemClock}) : _clock = clock;

  final MakrosDatabase _db;
  final Clock _clock;

  Future<void> save(MealPreferences prefs) => _db.transaction(() async {
    final now = _clock();
    final existing = await _row(prefs.userId);
    await _db
        .into(_db.mealPreferencesTable)
        .insertOnConflictUpdate(
          MealPreferencesTableCompanion.insert(
            userId: prefs.userId,
            diet: prefs.diet,
            allergies: prefs.allergies,
            exclusions: prefs.exclusions,
            likes: prefs.likes,
            maxPrepMinutes: Value(prefs.maxPrepMinutes),
            equipment: prefs.equipment,
            servingsPerMeal: Value(prefs.servingsPerMeal),
            budget: Value(prefs.budget),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            deletedAt: const Value(null),
            version: Value((existing?.version ?? 0) + 1),
          ),
        );
  });

  /// Préférences de l'utilisateur ; null s'il n'en a jamais saisi.
  Future<MealPreferences?> load(String userId) async {
    final row = await _row(userId);
    if (row == null || row.deletedAt != null) return null;
    return MealPreferences(
      userId: row.userId,
      diet: row.diet,
      allergies: row.allergies,
      exclusions: row.exclusions,
      likes: row.likes,
      maxPrepMinutes: row.maxPrepMinutes,
      equipment: row.equipment,
      servingsPerMeal: row.servingsPerMeal,
      budget: row.budget,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }

  Future<MealPreferencesRow?> _row(String userId) => (_db.select(
    _db.mealPreferencesTable,
  )..where((p) => p.userId.equals(userId))).getSingleOrNull();
}
