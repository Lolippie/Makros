import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  const user = 'u1';
  final today = DateTime.utc(2026, 12, 23); // mercredi
  final at = DateTime.utc(2026, 11, 1);
  late MakrosDatabase db;
  late ProfileRepository profiles;
  late MeasurementRepository measurements;
  late DailyTargetRepository targets;
  late TargetService service;
  var n = 0;

  Future<void> weigh(DateTime day, double kg) => measurements.saveWeight(
    WeightHistory(id: 'w${n++}', userId: user, weight: kg, measuredAt: day),
  );

  setUp(() async {
    db = MakrosDatabase(NativeDatabase.memory());
    profiles = ProfileRepository(db, clock: () => at);
    measurements = MeasurementRepository(db, clock: () => at);
    targets = DailyTargetRepository(db, clock: () => today);
    service = TargetService(
      profiles: profiles,
      measurements: measurements,
      weeks: WeekPlanRepository(db),
      targets: targets,
      transitions: TransitionRepository(db),
      meals: MealRepository(db),
      consents: ConsentRepository(db),
      newId: () => 't${n++}',
      clock: () => today,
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

  Future<void> setUpUser() async {
    await profiles.saveProfile(
      UserProfile(
        userId: user,
        birthDate: DateTime.utc(1995, 5, 4),
        height: 170,
        gender: Gender.female,
        activityLevel: ActivityLevel.moderatelyActive,
        createdAt: at,
        updatedAt: at,
      ),
    );
    await profiles.createGoal(
      UserGoal(
        id: 'g1',
        userId: user,
        type: GoalType.cut,
        targetWeight: 65,
        startDate: at,
      ),
    );
    for (var i = 0; i < 28; i++) {
      await weigh(today.subtract(Duration(days: i)), i.isEven ? 69.8 : 70.2);
    }
  }

  test('sans profil, objectif ou pesée : rien n\'est calculé', () async {
    expect(
      (await service.recalculate(user, today: today)).skipped,
      TargetRecalculationSkip.noProfile,
    );
    await profiles.saveProfile(
      UserProfile(
        userId: user,
        birthDate: DateTime.utc(2012, 1, 1),
        height: 160,
        gender: Gender.female,
        activityLevel: ActivityLevel.moderatelyActive,
        createdAt: at,
        updatedAt: at,
      ),
    );
    expect(
      (await service.recalculate(user, today: today)).skipped,
      TargetRecalculationSkip.underage,
    );
  });

  test(
    'semaine en cours et suivante, depuis aujourd\'hui, poids tendance',
    () async {
      await setUpUser();
      final r = await service.recalculate(user, today: today);
      expect(r.done, isTrue);
      expect(r.weightKg, closeTo(70, 0.1));
      expect(r.weeks.map((w) => w.weekStart), [
        DateTime.utc(2026, 12, 21),
        DateTime.utc(2026, 12, 28),
      ]);
      expect(r.weeks.first.report.saved, hasLength(5)); // mercredi → dimanche
      expect(r.weeks.last.report.saved, hasLength(7));
      expect(await targets.targetOn(user, DateTime.utc(2026, 12, 22)), isNull);
      final tomorrow = await targets.targetOn(user, DateTime.utc(2026, 12, 24));
      expect(tomorrow!.weightKg, r.weightKg);
      expect(tomorrow.goalId, 'g1');

      // Deuxième passage : aujourd'hui est figé, les jours à venir sont
      // remplacés.
      final again = await service.recalculate(user, today: today);
      expect(again.weeks.first.report.frozen, [today]);
      expect(again.weeks.first.report.saved, hasLength(4));
    },
  );

  test('semaine terminée : non recalculée', () async {
    await setUpUser();
    final r = await service.recalculateWeek(
      user,
      week: DateTime.utc(2026, 12, 14),
      today: today,
    );
    expect(r.weeks, isEmpty);
  });

  test(
    'recalcul proposé quand la tendance s\'écarte du poids utilisé',
    () async {
      await setUpUser();
      expect(
        await service.shouldSuggestRecalculation(user, today: today),
        isFalse,
      );
      await service.recalculate(user, today: today);
      expect(
        await service.shouldSuggestRecalculation(user, today: today),
        isFalse,
      );

      final later = DateTime.utc(2026, 12, 30);
      for (var i = 0; i < 7; i++) {
        await weigh(later.subtract(Duration(days: i)), 68.5);
      }
      expect(
        await service.shouldSuggestRecalculation(user, today: later),
        isTrue,
      );
    },
  );

  Future<void> eat(int daysAgo, double kcal) {
    final date = today.subtract(Duration(days: daysAgo));
    return MealRepository(db, clock: () => date).saveMeal(
      Meal(
        id: 'm${n++}',
        userId: user,
        date: date,
        type: MealType.lunch,
        items: [
          MealItem(
            id: 'i${n++}',
            foodId: 'f',
            foodName: 'f',
            macrosPer100: Macros(
              calories: kcal,
              protein: 0,
              carbohydrates: 0,
              fat: 0,
            ),
            quantity: 100,
          ),
        ],
        createdAt: date,
        updatedAt: date,
      ),
    );
  }

  test('transition : départ inconnu, puis ancienne cible proche', () async {
    await setUpUser();
    final none = await service.proposeTransition(user, today: today);
    expect(none.start, isNull);
    expect(none.transition, isNull);

    await service.recalculate(user, today: today);
    final close = await service.proposeTransition(user, today: today);
    expect(close.start!.source, TransitionStartSource.previousTarget);
    expect(close.transition, isNull); // écart sous 200 kcal
  });

  test('transition depuis l\'apport réel, appliquée en écart', () async {
    await setUpUser();
    for (var d = 1; d <= 7; d++) {
      await eat(d, 1000);
    }
    final p = await service.proposeTransition(user, today: today);
    expect(p.start!.source, TransitionStartSource.intake);
    // 1 000 kcal saisies : sous la dépense de repos (≈ 1 446 kcal), le
    // départ est relevé au plancher.
    expect(p.start!.raisedToMinimum, isTrue);
    final floor = p.start!.calories;
    expect(floor, closeTo(1446.2, 0.1));
    expect(p.lowering, isFalse);
    final t = p.transition!;
    expect(t.startDate, DateTime.utc(2026, 12, 24));
    expect(t.targetCalories, p.targetCalories);

    final r = await service.startTransition(user, t, today: today);
    expect(r.transition!.id, t.id);
    final tomorrow = await targets.targetOn(user, DateTime.utc(2026, 12, 24));
    expect(tomorrow!.referenceCaloriesKcal, closeTo(floor, 0.5));
    final week = await targets.targetOn(user, DateTime.utc(2026, 12, 31));
    expect(week!.referenceCaloriesKcal, closeTo(floor + 100, 0.5));

    // Une nouvelle transition annule la précédente.
    final second = (await service.proposeTransition(
      user,
      today: today,
    )).transition!;
    await service.startTransition(user, second, today: today);
    final stored = await TransitionRepository(db).forGoal('g1');
    expect(
      stored.firstWhere((s) => s.id == t.id).status,
      NutritionTransitionStatus.cancelled,
    );
  });

  test('dépense mesurée : le maintien est corrigé (borné)', () async {
    await setUpUser(); // poids stable à 70 kg sur 28 jours
    for (var d = 1; d <= 28; d++) {
      await eat(d, 2300);
    }
    final r = await service.recalculate(user, today: today);
    // Poids stable : la dépense réelle vaut l'apport saisi.
    expect(r.measured!.kcalPerDay, closeTo(2300, 30));
    expect(r.maintenanceCorrectionKcal, greaterThan(200));
    final calc = r.weeks.first.planning.calculation;
    expect(calc.maintenanceCorrectionKcal, greaterThan(200));
    expect(
      calc.maintenanceCorrectionKcal,
      lessThanOrEqualTo(
        0.15 * (calc.maintenanceCaloriesKcal - calc.maintenanceCorrectionKcal) +
            1e-6,
      ),
    );
  });

  test(
    'diet break : constat de stagnation, puis 10 jours au maintien',
    () async {
      await setUpUser(); // sèche depuis le 1er novembre, poids stable
      final before = await service.recalculate(user, today: today);
      final cut = before.weeks.first.planning.calculation;

      final proposal = (await service.proposeDietBreak(user, today: today))!;
      expect(proposal.finding.weightChangeKgPerWeek.abs(), lessThan(0.1));
      expect(proposal.startDate, DateTime.utc(2026, 12, 24));
      expect(proposal.endDate, DateTime.utc(2027, 1, 3));

      final r = await service.startDietBreak(user, today: today);
      expect(r.weeks.first.planning.usesDietBreak, isTrue);
      final goal = (await profiles.activeGoal(user, today))!.value;
      expect(goal.dietBreakStartDate, DateTime.utc(2026, 12, 24));

      double kcal(DateTime d) => r.weeks
          .expand((w) => w.planning.days)
          .firstWhere((t) => t.date == d)
          .caloriesKcal;
      expect(
        kcal(DateTime.utc(2026, 12, 24)),
        closeTo(cut.maintenanceCaloriesKcal, 1e-6),
      );
      expect(
        kcal(DateTime.utc(2027, 1, 3)),
        closeTo(cut.targetCaloriesKcal, 1e-6),
      );
      // Aujourd'hui reste figé à la cible de sèche.
      expect(
        (await targets.targetOn(user, today))!.referenceCaloriesKcal,
        closeTo(cut.targetCaloriesKcal, 1e-6),
      );

      // Pendant le diet break et les 3 semaines suivantes : rien de proposé.
      expect(await service.proposeDietBreak(user, today: today), isNull);
      await expectLater(
        service.startDietBreak(user, today: today),
        throwsStateError,
      );
    },
  );

  test('diet break : rien en grossesse ou allaitement', () async {
    await setUpUser();
    final p = (await profiles.profile(user))!;
    await profiles.saveProfile(
      UserProfile(
        userId: user,
        birthDate: p.birthDate,
        height: p.height,
        gender: p.gender,
        activityLevel: p.activityLevel,
        pregnantOrBreastfeeding: true,
        createdAt: at,
        updatedAt: at,
      ),
    );
    expect(await service.proposeDietBreak(user, today: today), isNull);
  });

  Future<void> updateGoal(UserGoal Function(UserGoal) change) async {
    final active = (await profiles.activeGoal(user, today))!;
    await profiles.updateGoal(
      change(active.value),
      expectedVersion: active.version,
    );
  }

  test('diet break dans la période : dépense non mesurée', () async {
    await setUpUser();
    for (var d = 1; d <= 28; d++) {
      await eat(d, 2300);
    }
    await updateGoal(
      (g) => g.copyWith(
        dietBreakStartDate: SetField<DateTime?>(DateTime.utc(2026, 12, 1)),
      ),
    );
    final r = await service.recalculate(user, today: today);
    expect(r.measured, isNull);
    expect(r.maintenanceCorrectionKcal, 0);
  });

  test('pendant un diet break : aucune transition proposée', () async {
    await setUpUser();
    await service.startDietBreak(user, today: today);
    expect(
      (await service.proposeTransition(user, today: today)).skipped,
      TargetRecalculationSkip.dietBreak,
    );
  });

  test(
    'sèche qui finit avant la fin du diet break : rien de proposé',
    () async {
      await setUpUser();
      await updateGoal((g) => g.close(endDate: DateTime.utc(2027, 1, 1)));
      expect(await service.proposeDietBreak(user, today: today), isNull);
      // Fin le dernier jour du diet break : proposé.
      await db
          .update(db.userGoals)
          .write(UserGoalsCompanion(endDate: Value(DateTime.utc(2027, 1, 2))));
      expect(await service.proposeDietBreak(user, today: today), isNotNull);
    },
  );

  test('avertissement médical non accepté : aucune cible', () async {
    expect(
      (await service.recalculate('u2', today: today)).skipped,
      TargetRecalculationSkip.disclaimerNotAccepted,
    );
  });
}
