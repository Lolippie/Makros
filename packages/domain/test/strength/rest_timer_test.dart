import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 30, 18);
  DateTime at(int seconds) => t0.add(Duration(seconds: seconds));
  int left(RestTimer timer, int seconds) =>
      timer.remaining(at(seconds)).inSeconds;

  final timer = RestTimer.start(const Duration(seconds: 90), now: t0);

  test('décompte jusqu’à zéro, jamais négatif', () {
    expect(timer.endsAt, at(90));
    expect(left(timer, 30), 60);
    expect(timer.isOver(at(89)), isFalse);
    expect(timer.isOver(at(90)), isTrue);
    expect(left(timer, 500), 0);
  });

  test('pause puis reprise', () {
    final paused = timer.pause(now: at(30));
    expect(paused.endsAt, isNull);
    expect(left(paused, 1000), 60);
    final resumed = paused.resume(now: at(1000));
    expect(resumed.endsAt, at(1060));
  });

  test('ajout et retrait de temps', () {
    final longer = timer.adjust(const Duration(seconds: 15), now: at(30));
    expect((left(longer, 30), longer.duration.inSeconds), (75, 105));
    final shorter = timer.adjust(const Duration(seconds: -120), now: at(30));
    expect(shorter.isOver(at(30)), isTrue);
    // Repos terminé : repart de maintenant.
    final again = timer.adjust(const Duration(seconds: 30), now: at(200));
    expect(left(again, 200), 30);
  });

  test('durée nulle refusée', () {
    expect(() => RestTimer.start(Duration.zero, now: t0), throwsArgumentError);
  });
}
