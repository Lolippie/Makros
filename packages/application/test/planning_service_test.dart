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
      newId: () => 'n${n++}',
      clock: () => today,
    );
    await weeks.saveWeekPlan(plan('w1', monday, 'Footing'));
  });
  tearDown(() => db.close());

  test('copie vers une semaine à venir', () async {
    await service.copyWeek(
      user,
      fromWeek: today,
      toWeek: nextMonday.add(const Duration(days: 3)),
      today: today,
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
    final replaced = await service.copyWeek(
      user,
      fromWeek: monday,
      toWeek: nextMonday,
      today: today,
      replace: true,
    );
    expect(replaced.id, 'w2');
    final stored = await weeks.weekOf(user, nextMonday);
    expect(stored!.id, 'w2');
    expect(stored.days.single.sessions.single.name, 'Footing');
  });
}
