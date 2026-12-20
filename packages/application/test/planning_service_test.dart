import 'package:drift/native.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  const user = 'u1';
  final today = DateTime.utc(2026, 12, 20); // dimanche
  final monday = DateTime.utc(2026, 12, 14);
  final nextMonday = DateTime.utc(2026, 12, 21);
  late MakrosDatabase db;
  late WeekPlanRepository weeks;
  late PlanningService service;
  var n = 0;

  WeekPlan plan(String id, DateTime weekStart, String session) => WeekPlan(
    id: id,
    userId: user,
    weekStart: weekStart,
    days: [
      PlannedActiveDay(
        id: '$id-d',
        weekPlanId: id,
        date: weekStart.add(const Duration(days: 1)),
        sessions: [
          PlannedSession(
            id: '$id-s',
            sportType: SportType.running,
            intensity: ActivityIntensity.moderate,
            durationMinutes: 45,
            name: session,
          ),
        ],
      ),
    ],
    createdAt: today,
    updatedAt: today,
  );

  setUp(() async {
    db = MakrosDatabase(NativeDatabase.memory());
    weeks = WeekPlanRepository(db, clock: () => today);
    service = PlanningService(
      weeks: weeks,
      targets: TargetService(
        profiles: ProfileRepository(db),
        measurements: MeasurementRepository(db),
        weeks: weeks,
        targets: DailyTargetRepository(db),
        transitions: TransitionRepository(db),
        meals: MealRepository(db),
        consents: ConsentRepository(db),
        newId: () => 'n${n++}',
      ),
      newId: () => 'n${n++}',
      clock: () => today,
    );
    await weeks.saveWeekPlan(plan('w1', monday, 'Footing'));
  });
  tearDown(() => db.close());

  test('copie vers une semaine à venir', () async {
    final result = await service.copyWeek(
      user,
      fromWeek: today,
      toWeek: nextMonday.add(const Duration(days: 3)),
      today: today,
    );
    // Recalcul lancé dans la foulée (ici sans profil : rien à calculer).
    expect(
      result.targets.skipped,
      TargetRecalculationSkip.disclaimerNotAccepted,
    );
    final copy = await weeks.weekOf(user, nextMonday);
    expect(copy, isNotNull);
    expect(copy!.days.single.date, DateTime.utc(2026, 12, 22));
    expect(copy.days.single.sessions.single.name, 'Footing');
    // La source est intacte.
    final source = await weeks.weekOf(user, monday);
    expect(source!.days.single.sessions.single.id, 'w1-s');
  });

  test('refus : semaine commencée, source vide', () async {
    expect(
      () => service.copyWeek(
        user,
        fromWeek: monday,
        toWeek: monday,
        today: today,
      ),
      throwsArgumentError,
    );
    expect(
      () => service.copyWeek(
        user,
        fromWeek: DateTime.utc(2026, 11, 2),
        toWeek: nextMonday,
        today: today,
      ),
      throwsStateError,
    );
  });

  test('semaine en cours : seuls les jours après aujourd\'hui', () async {
    final wednesday = DateTime.utc(2026, 12, 23);
    PlannedActiveDay at(String id, String weekId, DateTime date, String s) =>
        PlannedActiveDay(
          id: id,
          weekPlanId: weekId,
          date: date,
          sessions: [
            PlannedSession(
              id: '$id-s',
              sportType: SportType.gym,
              intensity: ActivityIntensity.high,
              durationMinutes: 60,
              name: s,
            ),
          ],
        );
    // Source : mardi 15 (→ mardi 22, passé) et vendredi 18 (→ vendredi 25).
    await weeks.saveWeekPlan(
      WeekPlan(
        id: 'w1',
        userId: user,
        weekStart: monday,
        days: [
          at('a', 'w1', DateTime.utc(2026, 12, 15), 'Haut'),
          at('b', 'w1', DateTime.utc(2026, 12, 18), 'Bas'),
        ],
        createdAt: today,
        updatedAt: today,
      ),
    );
    // Destination : mardi 22 (passé, gardé) et samedi 26 (à venir).
    await weeks.saveWeekPlan(
      WeekPlan(
        id: 'w2',
        userId: user,
        weekStart: nextMonday,
        days: [
          at('p', 'w2', DateTime.utc(2026, 12, 22), 'Fait'),
          at('q', 'w2', DateTime.utc(2026, 12, 26), 'Prévu'),
        ],
        createdAt: today,
        updatedAt: today,
      ),
    );
    await expectLater(
      service.copyWeek(
        user,
        fromWeek: monday,
        toWeek: wednesday,
        today: wednesday,
      ),
      throwsA(isA<WeekNotEmptyException>()),
    );
    final result = (await service.copyWeek(
      user,
      fromWeek: monday,
      toWeek: wednesday,
      today: wednesday,
      replace: true,
    )).plan;
    expect(result.days.map((d) => d.date), [
      DateTime.utc(2026, 12, 22),
      DateTime.utc(2026, 12, 25),
    ]);
    expect(result.days.first.id, 'p');
    expect(result.days.first.sessions.single.name, 'Fait');
    expect(result.days.last.sessions.single.name, 'Bas');
  });

  test('destination occupée : refus, sauf remplacement explicite', () async {
    await weeks.saveWeekPlan(plan('w2', nextMonday, 'Natation'));
    await expectLater(
      service.copyWeek(
        user,
        fromWeek: monday,
        toWeek: nextMonday,
        today: today,
      ),
      throwsA(isA<WeekNotEmptyException>()),
    );
    final replaced = (await service.copyWeek(
      user,
      fromWeek: monday,
      toWeek: nextMonday,
      today: today,
      replace: true,
    )).plan;
    expect(replaced.id, 'w2');
    final stored = await weeks.weekOf(user, nextMonday);
    expect(stored!.id, 'w2');
    expect(stored.days.single.sessions.single.name, 'Footing');
  });
}
