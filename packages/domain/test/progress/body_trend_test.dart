import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  DateTime d(int month, int day) => DateTime.utc(2026, month, day);

  test('tendance : depuis le début et sur 30 jours', () {
    final trend = bodyTrend([
      (d(12, 15), 80.5),
      (d(10, 1), 85),
      (d(11, 10), 83),
      (d(12, 1), 82),
    ])!;
    expect(trend.first, 85);
    expect(trend.latest, 80.5);
    expect(trend.changeSinceFirst, -4.5);
    // Dernière mesure au moins 30 jours avant le 15/12 : le 10/11.
    expect(trend.changeOverWindow, -2.5);
    expect(bodyTrend(const []), isNull);
    expect(bodyTrend([(d(12, 1), 82)])!.changeOverWindow, isNull);
  });

  test('masse musculaire : une seule unité, jamais convertie', () {
    MuscleMassHistory m(int day, double value, MuscleMassUnit unit) =>
        MuscleMassHistory(
          id: '$day',
          userId: 'u1',
          value: value,
          unit: unit,
          measuredAt: d(12, day),
        );
    final entries = [
      m(1, 38, MuscleMassUnit.percent),
      m(10, 31, MuscleMassUnit.kilogram),
      m(15, 39, MuscleMassUnit.percent),
    ];
    expect(
      muscleMassTrend(entries, MuscleMassUnit.percent)!.changeSinceFirst,
      1,
    );
    expect(muscleMassTrend(entries, MuscleMassUnit.kilogram)!.latest, 31);
  });

  test('mensurations : par tour', () {
    BodyMeasurement b(BodyMeasurementType t, double cm, int day) =>
        BodyMeasurement(
          id: '$t$day',
          userId: 'u1',
          type: t,
          centimeters: cm,
          measuredAt: d(12, day),
        );
    final trend = measurementTrend([
      b(BodyMeasurementType.waist, 82, 1),
      b(BodyMeasurementType.hips, 96, 1),
      b(BodyMeasurementType.waist, 80, 15),
    ], BodyMeasurementType.waist)!;
    expect(trend.changeSinceFirst, -2);
  });

  test('profil : seuls les champs du calcul proposent un recalcul', () {
    final at = DateTime.utc(2026, 12, 20);
    UserProfile p({
      double height = 170,
      ActivityLevel level = ActivityLevel.moderatelyActive,
      String? firstName,
    }) => UserProfile(
      userId: 'u1',
      birthDate: DateTime.utc(1995, 5, 4),
      height: height,
      gender: Gender.female,
      activityLevel: level,
      firstName: firstName,
      createdAt: at,
      updatedAt: at,
    );
    expect(profileChangesAffectingTargets(p(), p(firstName: 'Alex')), isEmpty);
    expect(profileChangesAffectingTargets(p(), p(height: 172)), {
      ProfileField.height,
    });
    expect(
      profileChangesAffectingTargets(p(), p(level: ActivityLevel.veryActive)),
      {ProfileField.activityLevel},
    );
  });
}
