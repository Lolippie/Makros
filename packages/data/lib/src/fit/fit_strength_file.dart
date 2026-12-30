import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Fichier illisible : pas un fichier FIT, tronqué ou abîmé.
class FitFormatException extends FormatException {
  const FitFormatException(super.message);
}

/// Une série active d'une séance de musculation Garmin.
class FitStrengthSet {
  const FitStrengthSet({
    required this.exercise,
    required this.named,
    required this.category,
    required this.reps,
    required this.weightKg,
  });

  /// Nom donné par Garmin, sinon nom générique de la catégorie, sinon null.
  final String? exercise;

  /// Vrai si le nom précis de l'exercice vient du fichier.
  final bool named;

  /// Catégorie d'exercice Garmin (voir [fitWarmUpCategory]).
  final int? category;
  final int? reps;

  /// Charge en kg ; null si la montre ne l'a pas enregistrée.
  final double? weightKg;
}

/// Catégorie Garmin « échauffement » (étirements, mobilité).
const fitWarmUpCategory = 31;

/// Séance de musculation lue dans un fichier FIT d'origine (export Garmin
/// Connect). Seuls les messages utiles sont gardés : ni position, ni
/// fréquence cardiaque.
class FitStrengthFile {
  const FitStrengthFile({
    required this.localStart,
    required this.fileKey,
    required this.sets,
  });

  /// Début de la séance à l'heure locale de la montre (valeur portée par un
  /// [DateTime] UTC : seul le jour civil compte).
  final DateTime localStart;

  /// Identité du fichier (appareil et date) : stable d'un export à l'autre.
  final String fileKey;

  /// Séries actives dans l'ordre, y compris celles sans répétition.
  final List<FitStrengthSet> sets;

  /// Identifiant de séance stable pour un utilisateur : réimporter le même
  /// fichier retombe sur la même séance.
  String workoutId(String userId) =>
      'fit-${sha256.convert(utf8.encode('$userId|$fileKey')).toString().substring(0, 32)}';

  /// Lit [bytes]. Lève [FitFormatException] si le fichier est invalide.
  static FitStrengthFile parse(Uint8List bytes) {
    final messages = _FitReader(bytes).read();
    final session = messages[_session]?.firstOrNull;
    final start = _int(session?[2]);
    if (start == null) {
      throw const FitFormatException('Fichier FIT sans séance.');
    }

    // Décalage horaire : heure locale moins heure UTC, message « activity ».
    final activity = messages[_activity]?.firstOrNull;
    final utc = _int(activity?[253]);
    final local = _int(activity?[5]);
    final offset = utc == null || local == null ? 0 : local - utc;
    // Au-delà d'un fuseau réel, valeur aberrante : ignorée.
    final safeOffset = offset.abs() <= 14 * 3600 ? offset : 0;

    final titles = <(int?, int?), String>{
      for (final m in messages[_exerciseTitle] ?? const <_Fields>[])
        if (m[2] case final String title when title.trim().isNotEmpty)
          (_int(m[0]), _int(m[1])): title.trim(),
    };
    final file = messages[_fileId]?.firstOrNull;
    return FitStrengthFile(
      localStart: DateTime.fromMillisecondsSinceEpoch(
        (_fitEpoch + start + safeOffset) * 1000,
        isUtc: true,
      ),
      fileKey: '${_int(file?[3])}-${_int(file?[4])}-$start',
      sets: List.unmodifiable([
        for (final m in messages[_set] ?? const <_Fields>[])
          if (_int(m[5]) == 1) _toSet(m, titles),
      ]),
    );
  }

  static FitStrengthSet _toSet(_Fields m, Map<(int?, int?), String> titles) {
    final category = _int(m[7]);
    final title = titles[(category, _int(m[8]))];
    final weight = _int(m[4]);
    return FitStrengthSet(
      exercise: title ?? _categoryNames[category],
      named: title != null,
      category: category,
      reps: _int(m[3]),
      weightKg: weight == null ? null : weight / 16,
    );
  }
}

/// Secondes entre 1970 et l'origine des dates FIT (31 décembre 1989, UTC).
const _fitEpoch = 631065600;

// Numéros des messages FIT utilisés.
const _fileId = 0;
const _session = 18;
const _activity = 34;
const _set = 225;
const _exerciseTitle = 264;
const _wanted = {_fileId, _session, _activity, _set, _exerciseTitle};

/// Champs d'un message : numéro → entier, texte, liste d'entiers ou null.
typedef _Fields = Map<int, Object?>;

/// Entier d'un champ ; premier élément renseigné d'un tableau.
int? _int(Object? value) => switch (value) {
  final int v => v,
  final List<int?> v => v.nonNulls.firstOrNull,
  _ => null,
};

/// Noms génériques par catégorie Garmin, quand le fichier n'a pas de titre.
const _categoryNames = {
  0: 'Développé pectoraux',
  1: 'Extension des mollets',
  3: 'Marche chargée',
  4: 'Rotation à la poulie',
  5: 'Gainage dynamique',
  6: 'Crunch',
  7: 'Curl',
  8: 'Soulevé de terre',
  9: 'Écarté',
  10: 'Hip thrust',
  11: 'Stabilité des hanches',
  12: 'Swing',
  13: 'Extension lombaire',
  14: 'Élévation latérale',
  15: 'Leg curl',
  16: 'Relevé de jambes',
  17: 'Fente',
  18: 'Haltérophilie',
  19: 'Planche',
  20: 'Pliométrie',
  21: 'Traction',
  22: 'Pompe',
  23: 'Rowing',
  24: 'Développé épaules',
  25: 'Stabilité des épaules',
  26: 'Shrug',
  27: 'Relevé de buste',
  28: 'Squat',
  29: 'Corps entier',
  30: 'Extension du triceps',
};

class _Definition {
  _Definition(this.global, this.endian, this.fields, this.developerSize);

  final int global;
  final Endian endian;
  final List<({int number, int size, int type})> fields;
  final int developerSize;
}

/// Décodeur FIT minimal : en-tête, somme de contrôle, définitions et
/// données. Les messages inutiles sont sautés.
class _FitReader {
  _FitReader(this._bytes) : _data = ByteData.sublistView(_bytes);

  final Uint8List _bytes;
  final ByteData _data;
  int _position = 0;
  int _end = 0;

  Map<int, List<_Fields>> read() {
    _readHeader();
    final definitions = <int, _Definition>{};
    final messages = <int, List<_Fields>>{};
    while (_position < _end) {
      final header = _bytes[_take(1)];
      if (header & 0x80 == 0 && header & 0x40 != 0) {
        definitions[header & 0x0F] = _definition(header & 0x20 != 0);
        continue;
      }
      // Bit de poids fort : en-tête à horodatage compressé.
      final local = header & 0x80 != 0 ? (header >> 5) & 3 : header & 0x0F;
      final definition = definitions[local];
      if (definition == null) {
        throw const FitFormatException('Fichier FIT incohérent.');
      }
      final wanted = _wanted.contains(definition.global);
      final fields = <int, Object?>{};
      for (final field in definition.fields) {
        final offset = _take(field.size);
        if (wanted) {
          fields[field.number] = _value(
            offset,
            field.size,
            field.type,
            definition.endian,
          );
        }
      }
      _take(definition.developerSize);
      if (wanted) (messages[definition.global] ??= []).add(fields);
    }
    return messages;
  }

  void _readHeader() {
    if (_bytes.length < 14 ||
        ascii.decode(_bytes.sublist(8, 12), allowInvalid: true) != '.FIT') {
      throw const FitFormatException('Ce fichier n’est pas un fichier FIT.');
    }
    final headerSize = _bytes[0];
    _end = headerSize + _data.getUint32(4, Endian.little);
    if (headerSize < 12 || _end + 2 > _bytes.length) {
      throw const FitFormatException('Fichier FIT incomplet.');
    }
    if (_crc(_end) != _data.getUint16(_end, Endian.little)) {
      throw const FitFormatException('Fichier FIT abîmé.');
    }
    _position = headerSize;
  }

  _Definition _definition(bool hasDeveloperFields) {
    final start = _take(5);
    final endian = _bytes[start + 1] == 1 ? Endian.big : Endian.little;
    final fields = <({int number, int size, int type})>[];
    for (var i = 0; i < _bytes[start + 4]; i++) {
      final at = _take(3);
      fields.add((
        number: _bytes[at],
        size: _bytes[at + 1],
        type: _bytes[at + 2] & 0x1F,
      ));
    }
    var developerSize = 0;
    if (hasDeveloperFields) {
      final count = _bytes[_take(1)];
      for (var i = 0; i < count; i++) {
        developerSize += _bytes[_take(3) + 1];
      }
    }
    return _Definition(
      _data.getUint16(start + 2, endian),
      endian,
      fields,
      developerSize,
    );
  }

  /// Réserve [count] octets et renvoie leur position.
  int _take(int count) {
    final start = _position;
    if (start + count > _end) {
      throw const FitFormatException('Fichier FIT incomplet.');
    }
    _position += count;
    return start;
  }

  /// Texte ou entiers non signés ; les autres types ne servent pas ici.
  Object? _value(int offset, int size, int type, Endian endian) {
    if (type == 7) {
      final raw = _bytes.sublist(offset, offset + size);
      final zero = raw.indexOf(0);
      return utf8.decode(
        zero < 0 ? raw : raw.sublist(0, zero),
        allowMalformed: true,
      );
    }
    final width = switch (type) {
      0 || 2 || 10 || 13 => 1,
      4 || 11 => 2,
      6 || 12 => 4,
      _ => 0,
    };
    if (width == 0 || size % width != 0) return null;
    // Valeur « absente » : tout à 1, ou 0 pour les types « z ».
    final zeroIsInvalid = type >= 10 && type <= 12;
    final values = <int?>[
      for (var i = offset; i < offset + size; i += width)
        switch (width) {
          1 => _valid(_data.getUint8(i), 0xFF, zeroIsInvalid),
          2 => _valid(_data.getUint16(i, endian), 0xFFFF, zeroIsInvalid),
          _ => _valid(_data.getUint32(i, endian), 0xFFFFFFFF, zeroIsInvalid),
        },
    ];
    return values.length == 1 ? values.single : values;
  }

  static int? _valid(int value, int max, bool zeroIsInvalid) =>
      value == (zeroIsInvalid ? 0 : max) ? null : value;

  int _crc(int length) => fitCrc(_bytes, length);
}

/// Somme de contrôle CRC-16 du format FIT sur les [length] premiers octets.
int fitCrc(List<int> bytes, int length) {
  var crc = 0;
  for (var i = 0; i < length; i++) {
    crc ^= bytes[i];
    for (var bit = 0; bit < 8; bit++) {
      crc = crc & 1 != 0 ? (crc >> 1) ^ 0xA001 : crc >> 1;
    }
  }
  return crc;
}
