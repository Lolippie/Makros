import 'package:drift/native.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  late MakrosDatabase db;
  final now = DateTime.utc(2026, 12, 2, 9);
  final monday = DateTime.utc(2026, 11, 30);

  setUp(() => db = MakrosDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  PlannedSession session(String id, {int minutes = 60}) => PlannedSession(
    id: id,
    sportType: SportType.running,
    intensity: ActivityIntensity.moderate,
    durationMinutes: minutes,
    name: 'Footing',
  );

  WeekPlan plan(List<PlannedActiveDay> days) => WeekPlan(
    id: 'w1',
    userId: 'u1',
    weekStart: monday,
    days: days,
    createdAt: now,
    updatedAt: now,
  );

  PlannedActiveDay day(int offset, List<PlannedSession> sessions) =>
      PlannedActiveDay(
        id: 'd$offset',
        weekPlanId: 'w1',
        date: monday.add(Duration(days: offset)),
        sessions: sessions,
      );

  group('WeekPlanRepository', () {
    test('aller-retour avec plusieurs séances, retrouvé par date', () async {
      final repo = WeekPlanRepository(db, clock: () => now);
      await repo.saveWeekPlan(
        plan([
          day(0, [session('a'), session('b', minutes: 30)]),
          day(3, [session('c')]),
        ]),
      );
      final read = (await repo.weekOf(
        'u1',
        monday.add(const Duration(days: 4)),
      ))!;
      expect(read.days.map((d) => d.id), ['d0', 'd3']);
      expect(read.days.first.sessions.map((s) => s.id), ['a', 'b']);
      expect(read.days.first.totalDurationMinutes, 90);
      expect(read.sessionCount, 3);
      expect(read.days.first.sessions.first.name, 'Footing');
      expect(await repo.weekOf('u2', monday), isNull);
    });

    test('nouvelle journée sur une date occupée ou supprimée : '
        'identifiant stocké réutilisé', () async {
      final repo = WeekPlanRepository(db, clock: () => now);
      await repo.saveWeekPlan(
        plan([
          day(0, [session('a')]),
          day(3, [session('c')]),
        ]),
      );
      await repo.saveWeekPlan(
        plan([
          day(0, [session('a')]),
        ]),
      );
      PlannedActiveDay renamed(int offset, String id, String s) =>
          PlannedActiveDay(
            id: id,
            weekPlanId: 'w1',
            date: monday.add(Duration(days: offset)),
            sessions: [session(s)],
          );
      await repo.saveWeekPlan(
        plan([renamed(0, 'x0', 'e'), renamed(3, 'x3', 'f')]),
      );
      final read = (await repo.weekOf('u1', monday))!;
      expect(read.days.map((d) => d.id), ['d0', 'd3']);
      expect(read.days.map((d) => d.sessions.single.id), ['e', 'f']);
    });

    test('journée et séance retirées : suppression logique', () async {
      final repo = WeekPlanRepository(db, clock: () => now);
      await repo.saveWeekPlan(
        plan([
          day(0, [session('a'), session('b')]),
          day(3, [session('c')]),
        ]),
      );
      await repo.saveWeekPlan(
        plan([
          day(0, [session('a')]),
        ]),
      );
      final read = (await repo.weekOf('u1', monday))!;
      expect(read.days.map((d) => d.id), ['d0']);
      expect(read.days.single.sessions.map((s) => s.id), ['a']);
      final deleted = await (db.select(
        db.plannedSessions,
      )..where((s) => s.deletedAt.isNotNull())).get();
      expect(deleted.map((s) => s.id).toSet(), {'b', 'c'});
    });

    test('semaine incohérente refusée sans écriture', () async {
      final repo = WeekPlanRepository(db, clock: () => now);
      final bad = WeekPlan(
        id: 'w1',
        userId: 'u1',
        weekStart: monday.add(const Duration(days: 1)),
        createdAt: now,
        updatedAt: now,
      );
      await expectLater(repo.saveWeekPlan(bad), throwsArgumentError);
      expect(await db.select(db.weekPlans).get(), isEmpty);
    });
  });

  group('MeasurementRepository', () {
    test('pesées : ordre chronologique, filtre, suppression logique', () async {
      final repo = MeasurementRepository(db, clock: () => now);
      for (final (id, d, kg) in [
        ('b', 2, 70.4),
        ('a', 1, 70.8),
        ('c', 3, 70.1),
      ]) {
        await repo.saveWeight(
          WeightHistory(
            id: id,
            userId: 'u1',
            weight: kg,
            measuredAt: DateTime.utc(2026, 12, d, 7),
          ),
        );
      }
      expect((await repo.weights('u1')).map((w) => w.id), ['a', 'b', 'c']);
      expect(
        (await repo.weights(
          'u1',
          since: DateTime.utc(2026, 12, 2),
        )).map((w) => w.id),
        ['b', 'c'],
      );
      await repo.deleteWeight('b');
      expect((await repo.weights('u1')).map((w) => w.id), ['a', 'c']);
      expect(await repo.weights('u2'), isEmpty);
    });

    test(
      'masse grasse : méthode conservée, valeurs absurdes refusées',
      () async {
        final repo = MeasurementRepository(db, clock: () => now);
        await repo.saveBodyFat(
          BodyFatHistory(
            id: 'f1',
            userId: 'u1',
            bodyFatPercentage: 24.5,
            measuredAt: DateTime.utc(2026, 12, 1, 8),
            measurementMethod: 'Impédance',
          ),
        );
        final read = (await repo.bodyFat('u1')).single;
        expect(read.measurementMethod, 'Impédance');
        expect(read.bodyFatPercentage, 24.5);
        await expectLater(
          repo.saveBodyFat(
            BodyFatHistory(
              id: 'f2',
              userId: 'u1',
              bodyFatPercentage: 120,
              measuredAt: now,
            ),
          ),
          throwsArgumentError,
        );
      },
    );
  });
}
