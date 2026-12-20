import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  final asOf = DateTime.utc(2026, 12, 20);
  const service = WeightProgressService();

  WeightProgressResult analyze(
    double Function(int daysAgo) weightAt, {
    double? target = 75,
    int days = 28,
  }) => service.analyze(
    userId: 'u1',
    measurements: [
      for (var i = 0; i < days; i++)
        WeightHistory(
          id: 'w$i',
          userId: 'u1',
          weight: weightAt(i),
          measuredAt: asOf.subtract(Duration(days: i)),
        ),
    ],
    referenceWeightKg: weightAt(days - 1),
    asOf: asOf,
    targetWeightKg: target,
  );

  test('perte régulière : date estimée et fourchette', () {
    // −0,1 kg/jour : 80 kg il y a 27 jours, 77,3 kg aujourd'hui.
    final p = projectWeight(analyze((d) => 77.3 + 0.1 * d));
    expect(p.status, WeightProjectionStatus.onTrack);
    expect(p.weeklyChangeKg, closeTo(-0.7, 0.05));
    expect(p.weeks, greaterThan(2));
    expect(p.earliestDate!.isBefore(p.estimatedDate!), isTrue);
    expect(p.latestDate!.isAfter(p.estimatedDate!), isTrue);
    expect(p.fastPace, isFalse);
  });

  test('mauvais sens, stable, sans cible, trop peu de pesées', () {
    expect(
      projectWeight(analyze((d) => 80 - 0.1 * d)).status,
      WeightProjectionStatus.wrongDirection,
    );
    expect(
      projectWeight(analyze((d) => 80)).status,
      WeightProjectionStatus.stalled,
    );
    expect(
      projectWeight(analyze((d) => 80, target: null)).status,
      WeightProjectionStatus.noTarget,
    );
    expect(
      projectWeight(analyze((d) => 80, days: 1)).status,
      WeightProjectionStatus.insufficientData,
    );
  });

  test('cible atteinte ; perte trop rapide signalée', () {
    expect(
      projectWeight(analyze((d) => 75.2 + 0.01 * d)).status,
      WeightProjectionStatus.reached,
    );
    // −0,2 kg/jour ≈ 1,4 kg/semaine sur ~90 kg : plus de 1 %/semaine.
    final fast = projectWeight(analyze((d) => 90 + 0.2 * d));
    expect(fast.fastPace, isTrue);
  });
}
