import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  final at = DateTime.utc(2026, 12, 20);
  final monday = DateTime.utc(2026, 12, 14);
  var n = 0;
  String newId() => 'id-${n++}';

  final source = WeekPlan(
    id: 'w1',
    userId: 'u1',
    weekStart: monday,
    days: [
      PlannedActiveDay(
        id: 'd1',
        weekPlanId: 'w1',
        date: monday.add(const Duration(days: 2)),
        targetMacros: const Macros(
          calories: 2500,
          protein: 140,
          carbohydrates: 300,
          fat: 70,
        ),
        sessions: [
          const PlannedSession(
            id: 's1',
            sportType: SportType.gym,
            intensity: ActivityIntensity.high,
            durationMinutes: 60,
            name: 'Jambes',
          ),
        ],
      ),
    ],
    createdAt: at,
    updatedAt: at,
  );

  test(
    'même jour de la semaine, nouveaux identifiants, cibles non copiées',
    () {
      final copy = copyWeekPlan(
        source,
        toWeekStart: DateTime.utc(2026, 12, 28),
        weekPlanId: 'w2',
        newId: newId,
        now: at,
      );
      final day = copy.days.single;
      expect(day.date, DateTime.utc(2026, 12, 30));
      expect(day.weekPlanId, 'w2');
      expect(day.id, isNot('d1'));
      expect(day.targetMacros, isNull);
      expect(day.sessions.single.name, 'Jambes');
      expect(day.sessions.single.id, isNot('s1'));
    },
  );

  test('destination invalide', () {
    expect(
      () => copyWeekPlan(
        source,
        toWeekStart: DateTime.utc(2026, 12, 29),
        weekPlanId: 'w2',
        newId: newId,
        now: at,
      ),
      throwsArgumentError,
    );
    expect(
      () => copyWeekPlan(
        source,
        toWeekStart: monday,
        weekPlanId: 'w2',
        newId: newId,
        now: at,
      ),
      throwsArgumentError,
    );
  });
}
