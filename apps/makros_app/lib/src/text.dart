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

/// Repas proposé par défaut selon l'heure.
MealType mealTypeAt(DateTime time) => switch (time.hour) {
  < 11 => MealType.breakfast,
  < 15 => MealType.lunch,
  < 18 => MealType.snack,
  _ => MealType.dinner,
};
