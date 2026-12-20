import 'package:drift/native.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  const user = 'u1';
  final today = DateTime.utc(2026, 12, 20);
  late MakrosDatabase db;
  late ProfileRepository profiles;
  late MeasurementRepository measurements;
  late ProgressService service;

  setUp(() {
    db = MakrosDatabase(NativeDatabase.memory());
    profiles = ProfileRepository(db, clock: () => today);
    measurements = MeasurementRepository(db, clock: () => today);
    service = ProgressService(profiles: profiles, measurements: measurements);
  });
  tearDown(() => db.close());

  Future<void> weighDaily() async {
    // −0,1 kg/jour sur 28 jours.
    for (var i = 0; i < 28; i++) {
      await measurements.saveWeight(
        WeightHistory(
          id: 'w$i',
          userId: user,
          weight: 77.3 + 0.1 * i,
          measuredAt: today.subtract(Duration(days: i)),
        ),
      );
    }
  }

  test('sans objectif de poids : noTarget', () async {
    await weighDaily();
    final p = await service.weightProjection(user, today: today);
    expect(p.status, WeightProjectionStatus.noTarget);
  });

  test('objectif actif et pesées : projection en cours', () async {
    await profiles.createGoal(
      UserGoal(
        id: 'g1',
        userId: user,
        type: GoalType.cut,
        targetWeight: 75,
        startDate: DateTime.utc(2026, 11, 1),
      ),
    );
    expect(
      (await service.weightProjection(user, today: today)).status,
      WeightProjectionStatus.insufficientData,
    );
    await weighDaily();
    final p = await service.weightProjection(user, today: today);
    expect(p.status, WeightProjectionStatus.onTrack);
    expect(p.weeklyChangeKg, closeTo(-0.7, 0.05));
    expect(p.estimatedDate!.isAfter(today), isTrue);
  });
}
