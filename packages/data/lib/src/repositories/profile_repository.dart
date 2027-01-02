import 'package:drift/drift.dart';
import 'package:makros_models/models.dart';

import '../database/makros_database.dart';
import 'repository_support.dart';

/// Profil et objectifs d'un utilisateur.
class ProfileRepository {
  ProfileRepository(this._db, {Clock clock = systemClock}) : _clock = clock;

  final MakrosDatabase _db;
  final Clock _clock;

  Future<UserProfile?> profile(String userId) async {
    final row =
        await (_db.select(_db.userProfiles)
              ..where((p) => p.userId.equals(userId) & p.deletedAt.isNull()))
            .getSingleOrNull();
    if (row == null) return null;
    return UserProfile(
      userId: row.userId,
      birthDate: row.birthDate,
      height: row.heightCm,
      gender: row.gender,
      activityLevel: row.activityLevel,
      pregnantOrBreastfeeding: row.pregnantOrBreastfeeding,
      maintenanceKcal: row.maintenanceKcal,
      variesWithSport: row.variesWithSport,
      firstName: row.firstName,
      lastName: row.lastName,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }

  Future<void> saveProfile(UserProfile profile) => _db.transaction(() async {
    if (!profile.height.isFinite || profile.height <= 0) {
      throw ArgumentError.value(profile.height, 'height');
    }
    final maintenance = profile.maintenanceKcal;
    if (maintenance != null &&
        !(maintenance >= UserProfile.minimumMaintenanceKcal &&
            maintenance <= UserProfile.maximumMaintenanceKcal)) {
      throw ArgumentError.value(maintenance, 'maintenanceKcal');
    }
    final now = _clock();
    final existing = await (_db.select(
      _db.userProfiles,
    )..where((p) => p.userId.equals(profile.userId))).getSingleOrNull();
    await _db
        .into(_db.userProfiles)
        .insertOnConflictUpdate(
          UserProfilesCompanion.insert(
            userId: profile.userId,
            birthDate: profile.birthDate,
            heightCm: profile.height,
            gender: profile.gender,
            activityLevel: profile.activityLevel,
            pregnantOrBreastfeeding: Value(profile.pregnantOrBreastfeeding),
            maintenanceKcal: Value(maintenance),
            variesWithSport: Value(profile.variesWithSport),
            firstName: Value(profile.firstName),
            lastName: Value(profile.lastName),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            deletedAt: const Value(null),
            version: Value((existing?.version ?? 0) + 1),
          ),
        );
  });

  /// Objectifs non supprimés, du plus récent au plus ancien.
  Future<List<Versioned<UserGoal>>> goals(String userId) async {
    final rows =
        await (_db.select(_db.userGoals)
              ..where((g) => g.userId.equals(userId) & g.deletedAt.isNull())
              ..orderBy([
                (g) => OrderingTerm(
                  expression: g.startDate,
                  mode: OrderingMode.desc,
                ),
              ]))
            .get();
    return [for (final row in rows) Versioned(_toGoal(row), row.version)];
  }

  /// Objectif actif au jour [asOf] (début ≤ asOf ≤ fin), le plus récent.
  Future<Versioned<UserGoal>?> activeGoal(String userId, DateTime asOf) async {
    for (final goal in await goals(userId)) {
      final g = goal.value;
      final started = !asOf.isBefore(g.startDate);
      final notEnded = g.endDate == null || !asOf.isAfter(g.endDate!);
      if (started && notEnded) return goal;
    }
    return null;
  }

  /// Crée un objectif (version 1). Le modèle est validé avant écriture.
  Future<void> createGoal(UserGoal goal) => _db.transaction(() async {
    goal.validate();
    final now = _clock();
    await _db
        .into(_db.userGoals)
        .insert(
          _goalCompanion(goal, createdAt: now, updatedAt: now, version: 1),
        );
  });

  /// Met à jour un objectif si sa version en base vaut [expectedVersion]
  /// (verrou optimiste). Indispensable pour les marqueurs « atteint » :
  /// une écriture concurrente ne doit pas être écrasée silencieusement.
  Future<int> updateGoal(UserGoal goal, {required int expectedVersion}) =>
      _db.transaction(() async {
        goal.validate();
        final row = await (_db.select(
          _db.userGoals,
        )..where((g) => g.id.equals(goal.id))).getSingleOrNull();
        if (row == null || row.version != expectedVersion) {
          throw ConcurrentModificationException(
            table: 'user_goals',
            id: goal.id,
            expectedVersion: expectedVersion,
            actualVersion: row?.version,
          );
        }
        if (row.userId != goal.userId) {
          throw ArgumentError('Objectif ${goal.id} d’un autre utilisateur.');
        }
        final next = expectedVersion + 1;
        await _db
            .update(_db.userGoals)
            .replace(
              _goalCompanion(
                goal,
                createdAt: row.createdAt,
                updatedAt: _clock(),
                version: next,
              ),
            );
        return next;
      });

  /// Supprime logiquement un objectif (remplacé ou arrêté le jour même).
  Future<void> deleteGoal(String goalId) =>
      (_db.update(
        _db.userGoals,
      )..where((g) => g.id.equals(goalId) & g.deletedAt.isNull())).write(
        UserGoalsCompanion.custom(
          deletedAt: Constant(_clock()),
          updatedAt: Constant(_clock()),
          version: _db.userGoals.version + const Constant(1),
        ),
      );

  UserGoalsCompanion _goalCompanion(
    UserGoal goal, {
    required DateTime createdAt,
    required DateTime updatedAt,
    required int version,
  }) => UserGoalsCompanion.insert(
    id: goal.id,
    userId: goal.userId,
    type: goal.type,
    targetWeight: Value(goal.targetWeight),
    targetBodyFatPercentage: Value(goal.targetBodyFatPercentage),
    targetBodyFatMeasurementMethod: Value(goal.targetBodyFatMeasurementMethod),
    targetWeightAchieved: Value(goal.targetWeightAchieved),
    targetBodyFatPercentageAchieved: Value(
      goal.targetBodyFatPercentageAchieved,
    ),
    targetWeightAchievedAt: Value(goal.targetWeightAchievedAt),
    targetBodyFatPercentageAchievedAt: Value(
      goal.targetBodyFatPercentageAchievedAt,
    ),
    startDate: goal.startDate,
    endDate: Value(goal.endDate),
    calorieAdjustmentPercentage: Value(goal.calorieAdjustmentPercentage),
    proteinGramsPerKg: Value(goal.proteinGramsPerKg),
    fatGramsPerKg: Value(goal.fatGramsPerKg),
    dietBreakStartDate: Value(goal.dietBreakStartDate),
    createdAt: createdAt,
    updatedAt: updatedAt,
    deletedAt: const Value(null),
    version: Value(version),
  );

  UserGoal _toGoal(UserGoalRow row) => UserGoal(
    id: row.id,
    userId: row.userId,
    type: row.type,
    targetWeight: row.targetWeight,
    targetBodyFatPercentage: row.targetBodyFatPercentage,
    targetBodyFatMeasurementMethod: row.targetBodyFatMeasurementMethod,
    targetWeightAchieved: row.targetWeightAchieved,
    targetBodyFatPercentageAchieved: row.targetBodyFatPercentageAchieved,
    targetWeightAchievedAt: row.targetWeightAchievedAt,
    targetBodyFatPercentageAchievedAt: row.targetBodyFatPercentageAchievedAt,
    startDate: row.startDate,
    endDate: row.endDate,
    calorieAdjustmentPercentage: row.calorieAdjustmentPercentage,
    proteinGramsPerKg: row.proteinGramsPerKg,
    fatGramsPerKg: row.fatGramsPerKg,
    dietBreakStartDate: row.dietBreakStartDate,
  );
}
