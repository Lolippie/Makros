import 'package:drift/native.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  late MakrosDatabase db;
  late ProfileRepository repo;
  final now = DateTime.utc(2026, 12, 2, 9);

  setUp(() {
    db = MakrosDatabase(NativeDatabase.memory());
    repo = ProfileRepository(db, clock: () => now);
  });
  tearDown(() => db.close());

  UserGoal goal({String id = 'g1', DateTime? start, DateTime? end}) => UserGoal(
    id: id,
    userId: 'u1',
    type: GoalType.cut,
    targetWeight: 60,
    targetBodyFatPercentage: 22,
    targetBodyFatMeasurementMethod: 'impédance',
    startDate: start ?? DateTime.utc(2026, 10, 1),
    endDate: end,
    dietBreakStartDate: DateTime.utc(2026, 11, 2),
  );

  test('profil : aller-retour et mise à jour', () async {
    final profile = UserProfile(
      userId: 'u1',
      birthDate: DateTime.utc(1995, 5, 10),
      height: 170,
      gender: Gender.female,
      activityLevel: ActivityLevel.lightlyActive,
      firstName: 'Ana',
      createdAt: now,
      updatedAt: now,
    );
    await repo.saveProfile(profile);
    await repo.saveProfile(
      UserProfile(
        userId: 'u1',
        birthDate: profile.birthDate,
        height: 171,
        gender: profile.gender,
        activityLevel: ActivityLevel.moderatelyActive,
        pregnantOrBreastfeeding: true,
        createdAt: now,
        updatedAt: now,
      ),
    );
    final read = (await repo.profile('u1'))!;
    expect(read.height, 171);
    expect(read.activityLevel, ActivityLevel.moderatelyActive);
    expect(read.pregnantOrBreastfeeding, isTrue);
    expect(read.birthDate, DateTime.utc(1995, 5, 10));
    expect((await db.select(db.userProfiles).getSingle()).version, 2);
    expect(await repo.profile('u2'), isNull);
  });

  test('maintien indiqué, cible égale et macros choisies', () async {
    await repo.saveProfile(
      UserProfile(
        userId: 'u1',
        birthDate: DateTime.utc(1995, 5, 10),
        height: 170,
        gender: Gender.female,
        activityLevel: ActivityLevel.lightlyActive,
        createdAt: now,
        updatedAt: now,
      ),
    );
    final before = (await repo.profile('u1'))!;
    expect(before.maintenanceKcal, isNull);
    expect(before.variesWithSport, isTrue);
    await repo.saveProfile(
      before.copyWith(
        maintenanceKcal: const SetField<double?>(2300),
        variesWithSport: false,
      ),
    );
    final after = (await repo.profile('u1'))!;
    expect(after.maintenanceKcal, 2300);
    expect(after.variesWithSport, isFalse);
    expect(after.height, 170);
    await expectLater(
      repo.saveProfile(
        after.copyWith(maintenanceKcal: const SetField<double?>(500)),
      ),
      throwsArgumentError,
    );

    final chosen = goal().copyWith(
      proteinGramsPerKg: const SetField<double?>(1.6),
      fatGramsPerKg: const SetField<double?>(1),
    );
    await repo.createGoal(chosen);
    expect((await repo.goals('u1')).single.value, chosen);
    await repo.deleteGoal('g1');
    expect(await repo.goals('u1'), isEmpty);
  });

  test('objectif : aller-retour fidèle (égalité du modèle)', () async {
    await repo.createGoal(goal());
    final read = (await repo.goals('u1')).single;
    expect(read.value, goal());
    expect(read.version, 1);
  });

  test('objectif actif selon la période', () async {
    await repo.createGoal(
      goal(
        id: 'old',
        start: DateTime.utc(2026, 1, 1),
        end: DateTime.utc(2026, 6, 30),
      ),
    );
    await repo.createGoal(goal(id: 'new', start: DateTime.utc(2026, 10, 1)));
    expect(
      (await repo.activeGoal('u1', DateTime.utc(2026, 12, 2)))!.value.id,
      'new',
    );
    expect(
      (await repo.activeGoal('u1', DateTime.utc(2026, 3, 1)))!.value.id,
      'old',
    );
    expect(await repo.activeGoal('u1', DateTime.utc(2026, 8, 1)), isNull);
  });

  test('marqueur atteint : verrou optimiste', () async {
    await repo.createGoal(goal());
    final read = (await repo.goals('u1')).single;
    final achieved = read.value.markAchieved(
      weight: true,
      achievedAt: DateTime.utc(2026, 12, 2),
    );
    final v2 = await repo.updateGoal(achieved, expectedVersion: read.version);
    expect(v2, 2);
    final stored = (await repo.goals('u1')).single;
    expect(stored.value.targetWeightAchieved, isTrue);
    expect(stored.value.targetWeightAchievedAt, DateTime.utc(2026, 12, 2));

    // Une seconde écriture basée sur l'ancienne lecture est refusée.
    await expectLater(
      repo.updateGoal(achieved, expectedVersion: read.version),
      throwsA(isA<ConcurrentModificationException>()),
    );
  });

  test('objectif invalide refusé avant écriture', () async {
    final invalid = UserGoal(
      id: 'bad',
      userId: 'u1',
      type: GoalType.cut,
      targetWeight: -1,
      startDate: DateTime.utc(2026, 10, 1),
    );
    await expectLater(repo.createGoal(invalid), throwsArgumentError);
    expect(await repo.goals('u1'), isEmpty);
  });
}
