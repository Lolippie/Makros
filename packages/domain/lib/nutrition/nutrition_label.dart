import 'package:makros_models/models.dart';

/// Texte lu sur une photo, avec sa place dans l'image (en pixels).
class LabelText {
  const LabelText(
    this.text, {
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;
  double get height => bottom - top;
}

enum LabelNutrient {
  calories,
  fat,
  saturatedFat,
  carbohydrates,
  sugars,
  fiber,
  protein,
  salt,
}

/// Valeurs pour 100 g ou 100 ml lues sur une étiquette : à faire vérifier.
/// Un nutriment absent n'a pas été lu de façon sûre.
class NutritionLabel {
  const NutritionLabel(this.values, {this.basis});

  final Map<LabelNutrient, double> values;

  /// Null si l'étiquette ne dit ni « 100 g » ni « 100 ml ».
  final NutritionBasis? basis;
}

/// Lit le tableau nutritionnel d'une étiquette française.
///
/// Les textes sont regroupés en lignes selon leur hauteur. La colonne
/// « pour 100 g » est repérée par son titre ; sans titre, c'est la première.
/// Dans le doute, la valeur est laissée de côté plutôt que devinée.
NutritionLabel readNutritionLabel(List<LabelText> texts) {
  final rows = _rows(texts);
  final header = _header(rows);
  final values = <LabelNutrient, double>{};
  for (final (i, row) in rows.indexed) {
    final text = row.map((t) => t.text).join(' ');
    final kcal = _pick(row, _kcal, header?.x);
    if (kcal != null && kcal <= 950) {
      values.putIfAbsent(LabelNutrient.calories, () => kcal);
    }
    final nutrient = _nutrient(text);
    if (nutrient == null) continue;
    var grams = _grams(row, header?.x);
    // Libellé sur deux lignes : « dont acides gras / saturés 1,2 g ».
    if (grams == null && i + 1 < rows.length) {
      final next = rows[i + 1];
      if (_nutrient(next.map((t) => t.text).join(' ')) == null &&
          next.first.centerY - row.first.centerY < row.first.height * 2) {
        grams = _grams(next, header?.x);
      }
    }
    if (grams != null && grams <= 100) {
      values.putIfAbsent(nutrient, () => grams!);
    }
  }
  return NutritionLabel(values, basis: header?.basis);
}

typedef _Header = ({double x, NutritionBasis basis});

final _hundred = RegExp(r'100\s*(g|ml)(?![a-z])', caseSensitive: false);
final _kcal = RegExp(
  r'(\d[\d\s]*(?:[.,]\d+)?)\s*k\s?cal',
  caseSensitive: false,
);
final _gram = RegExp(r'[<≤]?\s*(\d+(?:[.,]\d+)?)\s*(g(?![a-z])|mg)?');

List<List<LabelText>> _rows(List<LabelText> texts) {
  final sorted = [
    for (final t in texts)
      if (t.text.trim().isNotEmpty) t,
  ]..sort((a, b) => a.centerY.compareTo(b.centerY));
  final rows = <List<LabelText>>[];
  for (final t in sorted) {
    final last = rows.lastOrNull?.last;
    if (last != null &&
        (t.centerY - last.centerY).abs() <
            (t.height < last.height ? t.height : last.height) * .5) {
      rows.last.add(t);
    } else {
      rows.add([t]);
    }
  }
  for (final row in rows) {
    row.sort((a, b) => a.left.compareTo(b.left));
  }
  return rows;
}

_Header? _header(List<List<LabelText>> rows) {
  for (final t in rows.expand((r) => r)) {
    final match = _hundred.firstMatch(t.text);
    if (match == null) continue;
    return (
      x: _x(t, match),
      basis: match[1]!.toLowerCase() == 'ml'
          ? NutritionBasis.per100ml
          : NutritionBasis.per100g,
    );
  }
  return null;
}

/// Place horizontale de [match] dans le texte, au prorata des caractères.
double _x(LabelText t, Match match) =>
    t.left + (t.right - t.left) * (match.start + match.end) / 2 / t.text.length;

LabelNutrient? _nutrient(String raw) {
  final text = raw.toLowerCase().replaceAll(RegExp('[éèê]'), 'e');
  // Les sous-lignes d'abord : « dont acides gras saturés » contient « gras ».
  if (RegExp('mono|poly').hasMatch(text)) return null;
  if (text.contains('satur')) return LabelNutrient.saturatedFat;
  if (text.contains('sucre')) return LabelNutrient.sugars;
  if (RegExp('matieres? grasse|lipide').hasMatch(text)) {
    return LabelNutrient.fat;
  }
  if (text.contains('glucide')) return LabelNutrient.carbohydrates;
  if (text.contains('fibre')) return LabelNutrient.fiber;
  if (text.contains('proteine')) return LabelNutrient.protein;
  if (RegExp(r'\bsel\b').hasMatch(text)) return LabelNutrient.salt;
  return null;
}

double? _number(String text) =>
    double.tryParse(text.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'));

/// Valeur de la colonne en [x], sinon la première à gauche.
double? _pick(List<LabelText> row, RegExp pattern, double? x) {
  final found = [
    for (final t in row)
      for (final m in pattern.allMatches(t.text))
        if (_number(m[1]!) case final v?) (x: _x(t, m), value: v),
  ];
  return _nearest(found, x);
}

double? _nearest(List<({double x, double value})> found, double? x) {
  if (found.isEmpty) return null;
  if (x == null) return found.first.value;
  return found
      .reduce((a, b) => (b.x - x).abs() < (a.x - x).abs() ? b : a)
      .value;
}

double? _grams(List<LabelText> row, double? x) {
  final found = <({double x, double value})>[];
  for (final t in row) {
    // « O,5 g » : la lettre O lue à la place du zéro.
    final text = t.text.replaceAllMapped(
      RegExp(r'\b[oO](?=[.,]\d)|(?<=[.,]\d*)[oO]\b'),
      (_) => '0',
    );
    for (final m in _gram.allMatches(text)) {
      final after = text.substring(m.end).trimLeft();
      if (after.startsWith('%') || after.toLowerCase().startsWith('k')) {
        continue;
      }
      final value = _value(m[1]!, m[2]);
      if (value != null) found.add((x: _x(t, m), value: value));
    }
  }
  return _nearest(found, x);
}

/// Sans unité, un « 9 » final est souvent un « g » mal lu (« 0,59 » pour
/// « 0,5 g ») : corrigé si le reste est un nombre à décimale, sinon ignoré.
double? _value(String digits, String? unit) {
  final value = _number(digits);
  if (value == null) return null;
  if (unit == 'mg') return value / 1000;
  if (unit != null || !digits.endsWith('9')) return value;
  return RegExp(r'[.,]\d+9$').hasMatch(digits)
      ? _number(digits.substring(0, digits.length - 1))
      : null;
}
