import 'package:drift/native.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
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
      clock: () => today,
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
}
