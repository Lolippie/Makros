import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  final today = DateTime(2026, 12, 3, 14, 30);

  group('Règle de gel (décision du 3 décembre 2026)', () {
    bool canWrite(DateTime date, {bool exists = false}) =>
        DailyTargetFreezePolicy.canWrite(
          date: date,
          today: today,
          alreadyExists: exists,
        );

    test('jour futur : créé ou remplacé', () {
      final tomorrow = DateTime(2026, 12, 4);
      expect(canWrite(tomorrow), isTrue);
      expect(canWrite(tomorrow, exists: true), isTrue);
    });

    test('aujourd’hui : créé s’il manque, jamais remplacé', () {
      final morning = DateTime(2026, 12, 3, 7);
      expect(canWrite(morning), isTrue);
      expect(canWrite(morning, exists: true), isFalse);
    });

    test('jour passé : jamais écrit, même sans cible', () {
      final yesterday = DateTime(2026, 12, 2, 23, 59);
      expect(canWrite(yesterday), isFalse);
      expect(canWrite(yesterday, exists: true), isFalse);
    });
  });

  group('DailyTargetSnapshot', () {
    DailyTargetSnapshot snapshot(TargetFeasibility f, Macros? target) =>
        DailyTargetSnapshot(
          userId: 'u1',
          date: DateTime(2026, 12, 4, 18),
          target: target,
          feasibility: f,
          caloriesKcal: 2000,
          referenceCaloriesKcal: 1900,
          exerciseCaloriesKcal: 300,
          calculationVersion: 'makros-strength-v1',
          computedAt: DateTime.utc(2026, 12, 3),
        );
    const macros = Macros(
      calories: 2000,
      protein: 130,
      carbohydrates: 230,
      fat: 60,
    );

    test('date ramenée au jour civil', () {
      expect(
        snapshot(TargetFeasibility.valid, macros).date,
        DateTime.utc(2026, 12, 4),
      );
    });

    test('contrat faisabilité / cible', () {
      expect(
        () => snapshot(TargetFeasibility.invalid, macros),
        throwsArgumentError,
      );
      expect(
        () => snapshot(TargetFeasibility.warning, null),
        throwsArgumentError,
      );
      expect(snapshot(TargetFeasibility.invalid, null).target, isNull);
    });
  });
}
