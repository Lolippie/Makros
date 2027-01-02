import 'package:drift/native.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  const user = 'u1';
  final today = DateTime.utc(2027, 1, 6); // mercredi
  final tomorrow = DateTime.utc(2027, 1, 7);
  late MakrosDatabase db;
  late ProfileRepository profiles;
  late MeasurementRepository measurements;
  late WeekPlanRepository weeks;
  late DailyTargetRepository daily;
  late TargetService targets;
  late GoalService service;
  var n = 0;

  setUp(() async {
    db = MakrosDatabase(NativeDatabase.memory());
    profiles = ProfileRepository(db);
    measurements = MeasurementRepository(db);
    weeks = WeekPlanRepository(db);
    daily = DailyTargetRepository(db);
    String newId() => 'i${n++}';
    targets = TargetService(
      profiles: profiles,
      measurements: measurements,
      weeks: weeks,
      targets: daily,
      transitions: TransitionRepository(db),
      meals: MealRepository(db),
      consents: ConsentRepository(db),
      newId: newId,
    );
    service = GoalService(
      targets: targets,
      planning: PlanningService(weeks: weeks, targets: targets, newId: newId),
      newId: newId,
    );
    await ConsentRepository(db).record(
      Consent(
        userId: user,
        kind: ConsentKind.medicalDisclaimer,
        textVersion: medicalDisclaimerVersion,
        acceptedAt: today,
      ),
    );
  });
  tearDown(() => db.close());

  final profile = UserProfile(
    userId: user,
    birthDate: DateTime.utc(1998, 3, 14),
    height: 168,
    gender: Gender.female,
    activityLevel: ActivityLevel.lightlyActive,
    createdAt: today,
    updatedAt: today,
  );
  const gym = UsualSport(
    sportType: SportType.gym,
    intensity: ActivityIntensity.moderate,
    durationMinutes: 60,
    weekdays: [1, 3, 5],
  );

  UserGoal goal(
    String id, {
    GoalType type = GoalType.cut,
    double? target,
    DateTime? start,
  }) => UserGoal(
    id: id,
    userId: user,
    type: type,
    targetWeight: target,
    startDate: start ?? today,
  );

  Future<TargetRecalculation> start() => service.setGoal(
    goal('g1'),
    profile: profile,
    weightKg: 64,
    sport: const [gym],
    today: today,
  );

  test('aperçu identique aux cibles enregistrées ensuite', () async {
    final preview = (await targets.previewer(user, today: today)).preview(
      profile: profile,
      goal: goal('g1'),
      weightKg: 64,
      sport: const [gym],
    );
    final result = await start();
    expect(result.done, isTrue);
    final saved = await daily.targetsBetween(
      user,
      today,
      DateTime.utc(2027, 1, 17),
    );
    expect(saved, hasLength(12)); // mercredi → dimanche de la semaine 2
    expect(saved[1].date, tomorrow);
    expect(saved[1].caloriesKcal, closeTo(preview.tomorrow.caloriesKcal, 1e-6));
    expect(saved[1].referenceCaloriesKcal, closeTo(preview.averageKcal, 1e-6));
    // La semaine suivante répète le sport sans planning enregistré.
    expect(await weeks.weekOf(user, DateTime.utc(2027, 1, 11)), isNull);
    expect(
      saved.where((t) => t.exerciseCaloriesKcal > 0).map((t) => t.date.weekday),
      [3, 5, 1, 3, 5],
    );
  });

  test(
    'le temps passe : seules les semaines manquantes sont calculées',
    () async {
      await start();
      final before = await daily.targetsBetween(
        user,
        today,
        DateTime.utc(2027, 1, 17),
      );
      await targets.extend(user, today: today);
      await profiles.saveProfile(
        profile.copyWith(activityLevel: ActivityLevel.extraActive),
      );
      await targets.extend(user, today: DateTime.utc(2027, 1, 12));
      final after = await daily.targetsBetween(
        user,
        today,
        DateTime.utc(2027, 1, 24),
      );
      expect(after, hasLength(19));
      expect(
        after.take(12).map((t) => t.caloriesKcal),
        before.map((t) => t.caloriesKcal),
      );
      expect(after.last.caloriesKcal, greaterThan(before.last.caloriesKcal));
    },
  );

  test('garde-fous : poids visé trop bas et maigreur refusés', () async {
    await expectLater(
      service.setGoal(
        goal('g1', target: 50),
        profile: profile,
        weightKg: 64,
        today: today,
      ),
      throwsA(
        isA<UnsafeGoalException>().having(
          (e) => e.reason,
          'reason',
          TargetWeightIssue.tooLow,
        ),
      ),
    );
    await expectLater(
      service.setGoal(goal('g1'), profile: profile, weightKg: 50, today: today),
      throwsA(isA<UnsafeGoalException>()),
    );
    expect(await profiles.profile(user), isNull);
  });

  test('changement le même jour, puis un autre jour', () async {
    await start();
    await service.setGoal(
      goal('g2', type: GoalType.bulk),
      profile: profile,
      today: today,
    );
    expect((await profiles.goals(user)).single.value.id, 'g2');

    await service.setGoal(
      goal('g3', start: tomorrow),
      profile: profile,
      today: tomorrow,
    );
    final goals = await profiles.goals(user);
    expect(goals.map((g) => g.value.id), ['g3', 'g2']);
    expect(goals.last.value.endDate, today);
    expect((await service.current(user, tomorrow))!.id, 'g3');
  });

  test('paliers : le premier dès demain, puis chaque semaine', () async {
    await start();
    final now = (await daily.targetOn(user, tomorrow))!.referenceCaloriesKcal;
    final next = goal('g2', type: GoalType.maintenance);
    final preview = (await targets.previewer(
      user,
      today: today,
    )).preview(profile: profile, goal: next);
    final steps = service.steps(
      goalId: 'g2',
      currentKcal: now,
      newKcal: preview.averageKcal,
      today: today,
    )!;
    await service.setGoal(
      next,
      profile: profile,
      transition: steps,
      today: today,
    );
    final first = await daily.targetOn(user, tomorrow);
    expect(first!.referenceCaloriesKcal, closeTo(now + 100, 1e-6));
    final second = await daily.targetOn(user, DateTime.utc(2027, 1, 14));
    expect(second!.referenceCaloriesKcal, closeTo(now + 200, 1e-6));
    expect(
      service.steps(
        goalId: 'g2',
        currentKcal: 2000,
        newKcal: 2150,
        today: today,
      ),
      isNull,
    );
  });

  test('arrêt : aujourd\'hui reste, plus rien demain', () async {
    await start();
    await service.stop(user, today: today);
    expect(await service.current(user, today), isNull);
    expect(await daily.targetOn(user, today), isNotNull);
    expect(await daily.targetOn(user, tomorrow), isNull);
    await targets.extend(user, today: today);
    expect(await daily.targetOn(user, tomorrow), isNull);
    expect(await profiles.profile(user), isNotNull);

    // Reprise le même jour.
    await service.setGoal(goal('g2'), profile: profile, today: today);
    expect(await daily.targetOn(user, tomorrow), isNotNull);
  });

  group('modifications', () {
    test('recalcul proposé, cible gardée jusqu\'au dernier jour', () async {
      await start();
      final kept = (await daily.targetOn(user, tomorrow))!;
      final edit = await service.edit(
        user,
        profile: profile.copyWith(activityLevel: ActivityLevel.veryActive),
        today: today,
      );
      final suggestion = edit as RecalculationSuggested;
      expect(suggestion.currentKcal, kept.referenceCaloriesKcal);
      expect(suggestion.newKcal, greaterThan(suggestion.currentKcal + 100));
      expect(suggestion.keptUntil, DateTime.utc(2027, 1, 17));
      expect(
        (await daily.targetOn(user, tomorrow))!.caloriesKcal,
        kept.caloriesKcal,
      );
      await targets.recalculate(user, today: today);
      expect(
        (await daily.targetOn(user, tomorrow))!.referenceCaloriesKcal,
        closeTo(suggestion.newKcal, 1e-6),
      );
    });

    test('prénom ou même valeur : rien à proposer', () async {
      await start();
      expect(
        await service.edit(user, profile: profile, today: today),
        isA<ProfileSaved>(),
      );
    });

    test('une seule pesée par jour ; sport remplacé', () async {
      await start();
      final edit = await service.edit(
        user,
        weightKg: 66,
        sport: const [],
        today: today,
      );
      expect(edit, isA<RecalculationSuggested>());
      expect((await measurements.weights(user)).single.weight, 66);
      expect((await targets.previewer(user, today: today)).sport, isEmpty);
    });

    test('grossesse : passage au maintien', () async {
      await start();
      final edit = await service.edit(
        user,
        profile: profile.copyWith(pregnantOrBreastfeeding: true),
        today: today,
      );
      expect((edit as WeightLossStopped).block, WeightLossBlock.pregnancy);
      final now = (await service.current(user, today))!;
      expect(now.type, GoalType.maintenance);
      expect((await daily.targetOn(user, tomorrow))!.goalId, now.id);
    });

    test('moins de 18 ans : objectif arrêté', () async {
      await start();
      final edit = await service.edit(
        user,
        profile: profile.copyWith(birthDate: DateTime.utc(2010, 1, 1)),
        today: today,
      );
      expect(edit, isA<ProfileUnderage>());
      expect(await service.current(user, today), isNull);
    });
  });
}
