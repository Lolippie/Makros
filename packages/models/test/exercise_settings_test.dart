import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  test('nom normalisé, clé vide pour les réglages généraux', () {
    final s = ExerciseSettings(userId: 'u', exercise: '  Développé   Couché ');
    expect(s.exerciseKey, 'développé couché');
    expect(ExerciseSettings(userId: 'u').exerciseKey, '');
  });

  test('un champ absent hérite du réglage général', () {
    final general = ExerciseSettings(
      userId: 'u',
      restSeconds: 90,
      bestPeriodDays: 60,
    );
    final s = ExerciseSettings(
      userId: 'u',
      exercise: 'Squat',
      restSeconds: 180,
    ).inheriting(general);
    expect((s.restSeconds, s.bestPeriodDays, s.metric), (180, 60, null));
  });

  test('refuse les réglages incohérents', () {
    for (final invalid in [
      () => ExerciseSettings(userId: ''),
      () => ExerciseSettings(userId: 'u', exercise: '  '),
      () => ExerciseSettings(userId: 'u', restSeconds: 0),
      () => ExerciseSettings(userId: 'u', bestPeriodDays: 0),
    ]) {
      expect(invalid, throwsArgumentError);
    }
  });
}
