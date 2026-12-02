import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  final monday = DateTime.utc(2026, 11, 2);

  PlannedActiveDay day(int offset, {int sessions = 1, String plan = 'w1'}) =>
      PlannedActiveDay(
        id: 'd$offset',
        weekPlanId: plan,
        date: monday.add(Duration(days: offset)),
        sessions: [
          for (var i = 0; i < sessions; i++)
            PlannedSession(
              id: 's$i',
              sportType: SportType.gym,
              intensity: ActivityIntensity.moderate,
              durationMinutes: 60,
            ),
        ],
      );

  WeekPlan week(List<PlannedActiveDay> days, {DateTime? start}) => WeekPlan(
    id: 'w1',
    userId: 'u1',
    weekStart: start ?? monday,
    days: days,
    createdAt: monday,
    updatedAt: monday,
  );

  test('compte journées actives et séances, jours absents = repos', () {
    final plan = week([day(0, sessions: 2), day(2), day(4, sessions: 0)]);
    expect(() => plan.validate(), returnsNormally);
    expect(plan.activeDays, hasLength(2));
    expect(plan.sessionCount, 3);
    expect(plan.dayAt(monday.add(const Duration(days: 2)))!.id, 'd2');
    expect(plan.dayAt(monday.add(const Duration(days: 1))), isNull);
    expect(plan.weekEnd, DateTime.utc(2026, 11, 8));
  });

  test('semaines incohérentes rejetées', () {
    expect(
      () => week([], start: monday.add(const Duration(days: 1))).validate(),
      throwsArgumentError,
    );
    expect(() => week([day(7)]).validate(), throwsArgumentError);
    expect(() => week([day(1), day(1)]).validate(), throwsArgumentError);
    expect(() => week([day(1, plan: 'autre')]).validate(), throwsArgumentError);
  });
}
