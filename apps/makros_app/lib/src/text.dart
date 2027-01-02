import 'package:makros_models/models.dart';

/// Nombre à la française : une décimale sous 10, entier au-delà.
String formatNumber(double value) {
  if (value < 9.95) {
    final text = value.toStringAsFixed(1).replaceFirst('.', ',');
    return text.endsWith(',0') ? text.substring(0, text.length - 2) : text;
  }
  return value.round().toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+$)'),
    (_) => '\u00a0',
  );
}

/// Quantité dans un champ de saisie, sans arrondi visible inutile.
String formatInput(double value) {
  final text = value.toStringAsFixed(1).replaceFirst('.', ',');
  return text.endsWith(',0') ? text.substring(0, text.length - 2) : text;
}

double? parseNumber(String text) {
  final value = double.tryParse(text.trim().replaceFirst(',', '.'));
  return value == null || !value.isFinite || value < 0 ? null : value;
}

/// Texte comparable : sans accents ni majuscules.
String searchKey(String text) {
  const from = 'àâäáãçéèêëíìîïñóòôöõúùûüÿ';
  const to = 'aaaaaceeeeiiiinooooouuuuy';
  final buffer = StringBuffer();
  for (final char in text.trim().toLowerCase().split('')) {
    final i = from.indexOf(char);
    buffer.write(i < 0 ? char : to[i]);
  }
  return buffer.toString().replaceAll('œ', 'oe').replaceAll('æ', 'ae');
}

bool matchesSearch(String name, String query) =>
    searchKey(name).contains(searchKey(query));

String unitLabel(QuantityUnit unit) => switch (unit) {
  QuantityUnit.gram => 'g',
  QuantityUnit.milliliter => 'ml',
  QuantityUnit.serving => 'portion',
};

String quantityLabel(MealItem item) =>
    '${formatNumber(item.quantity)} ${unitLabel(item.unit)}';

extension MealTypeText on MealType {
  String get label => switch (this) {
    MealType.breakfast => 'Petit-déjeuner',
    MealType.lunch => 'Déjeuner',
    MealType.snack => 'Collation',
    MealType.dinner => 'Dîner',
  };

  /// « au déjeuner », « à la collation ».
  String get destination =>
      this == MealType.snack ? 'à la collation' : 'au ${label.toLowerCase()}';

  /// « de ce déjeuner », « de cette collation ».
  String get ownership => this == MealType.snack
      ? 'de cette collation'
      : 'de ce ${label.toLowerCase()}';
}

/// Repas dans l'ordre de la journée.
const mealsOfDay = [
  MealType.breakfast,
  MealType.lunch,
  MealType.snack,
  MealType.dinner,
];

const _days = [
  'Lundi',
  'Mardi',
  'Mercredi',
  'Jeudi',
  'Vendredi',
  'Samedi',
  'Dimanche',
];
const _months = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

/// « Lun ».
String dayShort(DateTime day) => weekdayShort(day.weekday);

/// Jour de 1 (lundi) à 7.
String weekdayLong(int weekday) => _days[weekday - 1];
String weekdayShort(int weekday) => weekdayLong(weekday).substring(0, 3);

/// « Lundi 4 ».
String dayLabel(DateTime day) => '${_days[day.weekday - 1]} ${day.day}';

/// « Hier », « Aujourd'hui », « Demain », sinon « Lundi 4 ».
String dayTitle(DateTime day, DateTime today) =>
    switch (day.difference(today).inDays) {
      -1 => 'Hier',
      0 => 'Aujourd’hui',
      1 => 'Demain',
      _ => dayLabel(day),
    };

/// « Lundi 4 janvier ».
String fullDayLabel(DateTime day) =>
    '${_days[day.weekday - 1]} ${dateLabel(day)}';

/// « 17 janvier ».
String dateLabel(DateTime day) => '${day.day} ${_months[day.month - 1]}';

/// « 14/03/1998 ».
String shortDate(DateTime day) =>
    '${'${day.day}'.padLeft(2, '0')}/${'${day.month}'.padLeft(2, '0')}/'
    '${day.year}';

/// Calories à la dizaine : une cible au kcal près serait une fausse précision.
double round10(double kcal) => (kcal / 10).round() * 10;

/// « Du 4 au 10 janvier », « Du 28 janvier au 3 février », « Le 4 janvier ».
String periodLabel(DateTime from, DateTime to) {
  final end = '${to.day} ${_months[to.month - 1]}';
  if (from == to) return 'Le $end';
  return from.month == to.month
      ? 'Du ${from.day} au $end'
      : 'Du ${from.day} ${_months[from.month - 1]} au $end';
}
