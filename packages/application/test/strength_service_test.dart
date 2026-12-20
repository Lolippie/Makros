import 'package:drift/native.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  const user = 'u1';
  final today = DateTime.utc(2026, 12, 20); // dimanche
  late MakrosDatabase db;
  late WeekPlanRepository weeks;
  late ProfileRepository profiles;
  late StrengthService service;
  var n = 0;

  setUp(() async {
    db = MakrosDatabase(NativeDatabase.memory());
    weeks = WeekPlanRepository(db, clock: () => today);
    profiles = ProfileRepository(db, clock: () => today);
    service = StrengthService(
      workouts: WorkoutRepository(db, clock: () => today),
      weeks: weeks,
      profiles: profiles,
    );
    await weeks.saveWeekPlan(
      WeekPlan(
        id: 'wp',
        userId: user,
        weekStart: DateTime.utc(2026, 12, 14),
        days: [
          PlannedActiveDay(
            id: 'd1',
            weekPlanId: 'wp',
            date: DateTime.utc(2026, 12, 16),
            sessions: const [
              PlannedSession(
                id: 'gym',
                sportType: SportType.gym,
                intensity: ActivityIntensity.moderate,
                durationMinutes: 60,
              ),
            ],
          ),
        ],
        createdAt: today,
        updatedAt: today,
      ),
    );
  });
  tearDown(() => db.close());

  Workout workout(DateTime date, double kg, {String? planned}) {
    final id = 'w${n++}';
    return Workout(
      id: id,
      userId: user,
      date: date,
      plannedSessionId: planned,
      sets: [
        WorkoutSet(
          id: 's${n++}',
          workoutId: id,
          exercise: 'Squat',
          reps: 5,
          weightKg: kg,
        ),
      ],
      createdAt: today,
      updatedAt: today,
    );
  }

  test('séance rattachée à la séance prévue du jour, ou seule', () async {
    await service.logWorkout(
      workout(DateTime.utc(2026, 12, 16), 100, planned: 'gym'),
    );
    await service.logWorkout(workout(DateTime.utc(2026, 12, 18), 102.5));
    await expectLater(
      service.logWorkout(
        workout(DateTime.utc(2026, 12, 17), 100, planned: 'gym'),
      ),
      throwsArgumentError,
    );
    final p = (await service.progress(user, today: today)).single;
    expect(p.best.weightKg, 102.5);
    expect(p.sessions, 2);
  });

  test('constat de stagnation, précisé en sèche', () async {
    await profiles.createGoal(
      UserGoal(
        id: 'g1',
        userId: user,
        type: GoalType.cut,
        startDate: DateTime.utc(2026, 10, 1),
      ),
    );
    for (final (daysAgo, kg) in [(30, 100.0), (15, 97.5), (8, 100.0)]) {
      await service.logWorkout(
        workout(today.subtract(Duration(days: daysAgo)), kg),
      );
    }
    expect(await service.stalls(user, today: today), isEmpty);
    await service.logWorkout(
      workout(today.subtract(const Duration(days: 1)), 100),
    );
    final stall = (await service.stalls(user, today: today)).single;
    expect(stall.exercise, 'Squat');
    expect(stall.duringCut, isTrue);
  });

  test('ancienne séance modifiable après un changement de planning', () async {
    final w = workout(DateTime.utc(2026, 12, 16), 100, planned: 'gym');
    await service.logWorkout(w);
    // Planning remplacé : la séance prévue « gym » disparaît.
    await weeks.saveWeekPlan(
      WeekPlan(
        id: 'wp',
        userId: user,
        weekStart: DateTime.utc(2026, 12, 14),
        createdAt: today,
        updatedAt: today,
      ),
    );
    await service.logWorkout(
      Workout(
        id: w.id,
        userId: user,
        date: w.date,
        plannedSessionId: 'gym',
        notes: 'Bonne séance',
        sets: w.sets,
        createdAt: today,
        updatedAt: today,
      ),
    );
    // Changer de jour revérifie le rattachement.
    await expectLater(
      service.logWorkout(
        Workout(
          id: w.id,
          userId: user,
          date: DateTime.utc(2026, 12, 17),
          plannedSessionId: 'gym',
          sets: const [],
          createdAt: today,
          updatedAt: today,
        ),
      ),
      throwsArgumentError,
    );
  });
}
