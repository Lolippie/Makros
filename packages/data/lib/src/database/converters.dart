import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:makros_core/makros_core.dart';

/// Jour civil stocké en texte `AAAA-MM-JJ` : aucune dépendance au fuseau
/// horaire, tri lexicographique = tri chronologique.
class CivilDayConverter extends TypeConverter<DateTime, String> {
  const CivilDayConverter();

  @override
  DateTime fromSql(String fromDb) {
    final parts = fromDb.split('-');
    if (parts.length != 3) {
      throw FormatException('Jour civil invalide en base : $fromDb');
    }
    return DateTime.utc(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  @override
  String toSql(DateTime value) => formatCivilDay(value);
}

/// Format `AAAA-MM-JJ` d'un jour civil (utilisé aussi dans les requêtes).
String formatCivilDay(DateTime value) {
  final day = civilDay(value);
  final y = day.year.toString().padLeft(4, '0');
  final m = day.month.toString().padLeft(2, '0');
  final d = day.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Liste de textes stockée en JSON (`["four","micro-ondes"]`), en local
/// comme sur Supabase (colonne text) : la synchronisation la transporte
/// telle quelle.
class StringListConverter extends TypeConverter<List<String>, String> {
  const StringListConverter();

  @override
  List<String> fromSql(String fromDb) =>
      (jsonDecode(fromDb) as List).cast<String>();

  @override
  String toSql(List<String> value) => jsonEncode(value);
}
