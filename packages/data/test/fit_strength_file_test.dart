import 'dart:typed_data';

import 'package:makros_data/makros_data.dart';
import 'package:test/test.dart';

import 'support/fit_builder.dart';

void main() {
  final start = DateTime.utc(2026, 12, 30, 17);

  test('lit exercices, répétitions et charges, sans les repos', () {
    final file = FitStrengthFile.parse(
      buildFit(
        startUtc: start,
        titles: {(0, 8): 'Développé couché incliné'},
        sets: [
          fakeSet(0, 8, 8, 18),
          fakeRest,
          fakeSet(0, 8, 6, 20.5),
          fakeSet(0, 8, 0, 20),
        ],
      ),
    );
    expect(file.sets.map((s) => (s.reps, s.weightKg)), [
      (8, 18.0),
      (6, 20.5),
      (0, 20.0),
    ]);
    expect(file.sets.first.exercise, 'Développé couché incliné');
    expect(file.sets.first.named, isTrue);
  });

  test('sans titre : nom de la catégorie ; valeurs absentes : null', () {
    final file = FitStrengthFile.parse(
      buildFit(
        startUtc: start,
        sets: [fakeSet(28, 1, 5, null), fakeSet(null, null, null, 10)],
      ),
    );
    final [squat, unknown] = file.sets;
    expect(
      (squat.exercise, squat.named, squat.weightKg),
      ('Squat', false, null),
    );
    expect((unknown.exercise, unknown.reps), (null, null));
  });

  test('le jour est celui de la montre, pas celui de l’UTC', () {
    final file = FitStrengthFile.parse(
      buildFit(startUtc: DateTime.utc(2026, 12, 30, 23, 30)),
    );
    expect(file.localStart, DateTime.utc(2026, 12, 31, 0, 30));
  });

  test('identifiant stable par fichier, différent par utilisateur', () {
    FitStrengthFile parse(int serial) =>
        FitStrengthFile.parse(buildFit(startUtc: start, serial: serial));
    expect(parse(1).workoutId('u1'), parse(1).workoutId('u1'));
    expect(parse(1).workoutId('u1'), isNot(parse(1).workoutId('u2')));
    expect(parse(1).workoutId('u1'), isNot(parse(2).workoutId('u1')));
  });

  test('refuse un fichier étranger, tronqué, abîmé ou sans séance', () {
    final valid = buildFit(startUtc: start);
    final damaged = Uint8List.fromList(valid)..[30] ^= 0xFF;
    for (final bytes in [
      Uint8List(0),
      Uint8List.fromList(List.filled(100, 7)),
      valid.sublist(0, valid.length - 10),
      damaged,
      buildFit(startUtc: start, session: false),
    ]) {
      expect(
        () => FitStrengthFile.parse(bytes),
        throwsA(isA<FitFormatException>()),
      );
    }
  });
}
