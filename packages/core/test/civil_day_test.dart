import 'package:makros_core/makros_core.dart';
import 'package:test/test.dart';

void main() {
  test('civilDay garde année, mois et jour, en UTC à minuit', () {
    expect(civilDay(DateTime(2026, 11, 5, 23, 59)), DateTime.utc(2026, 11, 5));
    expect(civilDay(DateTime.utc(2026, 3, 29, 1)), DateTime.utc(2026, 3, 29));
    expect(civilDay(DateTime(2026, 11, 5)).isUtc, isTrue);
  });

  test('deux heures du même jour civil donnent la même clé', () {
    expect(
      civilDay(DateTime(2026, 1, 1, 0, 1)),
      civilDay(DateTime(2026, 1, 1, 23)),
    );
  });
}
