import 'dart:convert';
import 'dart:typed_data';

import 'package:makros_data/src/fit/fit_strength_file.dart' show fitCrc;

/// Série d'un fichier FIT fabriqué pour les tests (aucune donnée réelle).
typedef FakeSet = ({
  bool active,
  int? category,
  int? exercise,
  int? reps,
  double? kg,
});

FakeSet fakeSet(int? category, int? exercise, int? reps, double? kg) =>
    (active: true, category: category, exercise: exercise, reps: reps, kg: kg);

const FakeSet fakeRest = (
  active: false,
  category: null,
  exercise: null,
  reps: null,
  kg: null,
);

/// Fabrique un fichier FIT de musculation commençant à [startUtc].
Uint8List buildFit({
  required DateTime startUtc,
  Duration offset = const Duration(hours: 1),
  Map<(int, int), String> titles = const {},
  List<FakeSet> sets = const [],
  int serial = 42,
  bool session = true,
}) {
  final body = BytesBuilder();
  final start = startUtc.millisecondsSinceEpoch ~/ 1000 - 631065600;
  void u16(int v) => body.add([v & 0xFF, v >> 8 & 0xFF]);
  void u32(int v) {
    u16(v & 0xFFFF);
    u16(v >> 16 & 0xFFFF);
  }

  void define(int local, int global, List<(int, int, int)> fields) {
    body.add([0x40 | local, 0, 0]);
    u16(global);
    body.addByte(fields.length);
    for (final (number, size, type) in fields) {
      body.add([number, size, type]);
    }
  }

  // file_id : numéro de série, date de création.
  define(0, 0, [(3, 4, 0x8C), (4, 4, 0x86)]);
  body.addByte(0);
  u32(serial);
  u32(start);
  // Message inutile (fréquence cardiaque) : doit être sauté.
  define(1, 20, [(3, 1, 0x02)]);
  body.add([1, 120]);
  define(2, 264, [(0, 2, 0x84), (1, 2, 0x84), (2, 40, 0x07)]);
  for (final MapEntry(key: (category, exercise), :value) in titles.entries) {
    body.addByte(2);
    u16(category);
    u16(exercise);
    final text = utf8.encode(value);
    body.add([...text, ...List.filled(40 - text.length, 0)]);
  }
  // Catégorie et exercice : tableaux, comme dans les vrais fichiers.
  define(3, 225, [
    (3, 2, 0x84),
    (4, 2, 0x84),
    (5, 1, 0x02),
    (7, 4, 0x84),
    (8, 4, 0x84),
  ]);
  for (final s in sets) {
    body.addByte(3);
    u16(s.reps ?? 0xFFFF);
    u16(s.kg == null ? 0xFFFF : (s.kg! * 16).round());
    body.addByte(s.active ? 1 : 0);
    u16(s.category ?? 0xFFFF);
    u16(s.category ?? 0xFFFF);
    u16(s.exercise ?? 0xFFFF);
    u16(s.exercise ?? 0xFFFF);
  }
  if (session) {
    define(4, 18, [(2, 4, 0x86)]);
    body.addByte(4);
    u32(start);
  }
  define(5, 34, [(253, 4, 0x86), (5, 4, 0x86)]);
  body.addByte(5);
  u32(start + 3600);
  u32(start + 3600 + offset.inSeconds);

  final data = body.takeBytes();
  final header = ByteData(14)
    ..setUint8(0, 14)
    ..setUint8(1, 0x20)
    ..setUint32(4, data.length, Endian.little);
  final bytes = <int>[...header.buffer.asUint8List(), ...data];
  bytes.setRange(8, 12, ascii.encode('.FIT'));
  final crc = fitCrc(bytes, bytes.length);
  return Uint8List.fromList([...bytes, crc & 0xFF, crc >> 8]);
}
