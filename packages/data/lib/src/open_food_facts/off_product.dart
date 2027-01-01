import 'package:makros_models/models.dart';

/// Mention obligatoire (licence ODbL) à afficher près des données issues
/// d'Open Food Facts.
const openFoodFactsAttribution =
    'Données : Open Food Facts (openfoodfacts.org), licence ODbL.';

/// Candidat d'une recherche : de quoi l'afficher et le comparer. La fiche
/// complète se lit ensuite par code-barres.
class OffSearchHit {
  const OffSearchHit({
    required this.barcode,
    required this.name,
    this.brand,
    this.macros,
  });

  /// Null si le résultat n'a ni code-barres valide ni nom.
  static OffSearchHit? tryParse(Map<String, Object?> json) {
    final code = json['code'];
    final name = json['product_name'];
    if (code is! String || name is! String || name.trim().isEmpty) {
      return null;
    }
    if (!RegExp(r'^\d{8,14}$').hasMatch(code)) return null;
    return OffSearchHit(
      barcode: code,
      name: name.trim(),
      brand: _brand(json['brands']),
      macros: _macros(json['nutriments']),
    );
  }

  final String barcode;
  final String name;
  final String? brand;

  /// Pour 100 g ou 100 ml ; null si une valeur obligatoire manque ou est
  /// impossible.
  final Macros? macros;

  static Macros? _macros(Object? nutriments) {
    if (nutriments is! Map) return null;
    final product = OffProduct.fromJson({
      'product_name': '-',
      'nutriments': nutriments,
    });
    final macros = product.toFood()?.macros;
    return macros == null || macros.exceedsCalories ? null : macros;
  }

  String get displayName => brand == null ? name : '$name ($brand)';

  /// Marques : chaîne « A, B » ou liste d'étiquettes « xx:greenweez ».
  static String? _brand(Object? value) {
    final first = switch (value) {
      String s => s.split(',').first,
      List l when l.isNotEmpty && l.first is String => l.first as String,
      _ => null,
    };
    if (first == null) return null;
    final cleaned = first.replaceFirst(RegExp(r'^[a-z]{2}:'), '').trim();
    if (cleaned.isEmpty) return null;
    return cleaned[0].toUpperCase() + cleaned.substring(1);
  }
}

/// Champ nutritionnel obligatoire absent d'une fiche.
enum OffMissingField { name, calories, protein, carbohydrates, fat }

/// Fiche produit Open Food Facts, telle que reçue (valeurs nullables).
///
/// Les données sont communautaires : rien n'est inventé. Une fiche sans
/// calories, protéines, glucides ou lipides est « incomplète » et ne devient
/// pas un [Food] ; l'utilisateur doit compléter ou confirmer (FOOD-07).
class OffProduct {
  const OffProduct({
    required this.barcode,
    required this.name,
    required this.brand,
    required this.imageUrl,
    required this.nutritionBasis,
    required this.servingSize,
    required this.calories,
    required this.protein,
    required this.carbohydrates,
    required this.fat,
    required this.fiber,
    required this.sugars,
    required this.saturatedFat,
    required this.salt,
  });

  /// Construit la fiche depuis l'objet `product` de l'API.
  factory OffProduct.fromJson(Map<String, Object?> json) {
    final nutriments =
        (json['nutriments'] as Map?)?.cast<String, Object?>() ??
        const <String, Object?>{};
    final basis = _basis(json);
    final suffix = '_100g';
    double? per100(String key) => _number(nutriments['$key$suffix']);

    // kcal en priorité ; sinon conversion depuis les kJ (1 kcal = 4,184 kJ).
    final kcal = per100('energy-kcal');
    final kj = per100('energy-kj') ?? per100('energy');
    final calories = kcal ?? (kj == null ? null : kj / 4.184);

    return OffProduct(
      barcode: _text(json['code']) ?? '',
      name: _text(json['product_name_fr']) ?? _text(json['product_name']),
      brand: _text(json['brands'])?.split(',').first.trim(),
      imageUrl: _text(json['image_front_small_url']),
      nutritionBasis: basis,
      servingSize: _positive(_number(json['serving_quantity'])),
      calories: calories,
      protein: per100('proteins'),
      carbohydrates: per100('carbohydrates'),
      fat: per100('fat'),
      fiber: per100('fiber'),
      sugars: per100('sugars'),
      saturatedFat: per100('saturated-fat'),
      salt: per100('salt'),
    );
  }

  final String barcode;
  final String? name;
  final String? brand;
  final String? imageUrl;
  final NutritionBasis nutritionBasis;
  final double? servingSize;
  final double? calories;
  final double? protein;
  final double? carbohydrates;
  final double? fat;
  final double? fiber;
  final double? sugars;
  final double? saturatedFat;
  final double? salt;

  /// Nom affiché : « Nom (Marque) » si la marque est connue.
  String? get displayName {
    if (name == null) return null;
    if (brand == null || brand!.isEmpty) return name;
    return '$name ($brand)';
  }

  List<OffMissingField> get missingFields => [
    if (displayName == null) OffMissingField.name,
    if (calories == null) OffMissingField.calories,
    if (protein == null) OffMissingField.protein,
    if (carbohydrates == null) OffMissingField.carbohydrates,
    if (fat == null) OffMissingField.fat,
  ];

  /// Valeurs physiquement impossibles pour 100 g / 100 ml (souvent une
  /// erreur d'unité dans la fiche communautaire) : grammes > 100, somme des
  /// macros > 105 g, énergie > 950 kcal (la graisse pure en fait ~900).
  List<String> get implausibleValues {
    final grams = {
      'protéines': protein,
      'glucides': carbohydrates,
      'lipides': fat,
      'fibres': fiber,
      'sucres': sugars,
      'AG saturés': saturatedFat,
      'sel': salt,
    };
    final issues = [
      for (final entry in grams.entries)
        if ((entry.value ?? 0) > 100) entry.key,
    ];
    final total = (protein ?? 0) + (carbohydrates ?? 0) + (fat ?? 0);
    if (total > 105) issues.add('somme des macronutriments');
    if ((calories ?? 0) > 950) issues.add('énergie');
    if (sugars != null &&
        carbohydrates != null &&
        sugars! > carbohydrates! + 0.5) {
      issues.add('sucres supérieurs aux glucides');
    }
    if (saturatedFat != null && fat != null && saturatedFat! > fat! + 0.5) {
      issues.add('AG saturés supérieurs aux lipides');
    }
    return issues;
  }

  /// Utilisable sans confirmation : complète et plausible.
  bool get isComplete => missingFields.isEmpty && implausibleValues.isEmpty;

  /// Aliment prêt à l'emploi, ou null si la fiche est incomplète.
  /// Identifiant stable : `off-<code-barres>`.
  Food? toFood() {
    if (!isComplete) return null;
    final hasSecondary = sugars != null || saturatedFat != null || salt != null;
    return Food(
      id: 'off-$barcode',
      name: displayName!,
      barcode: barcode,
      imageUrl: imageUrl,
      nutritionBasis: nutritionBasis,
      servingSize: servingSize,
      macros: Macros(
        calories: calories!,
        protein: protein!,
        carbohydrates: carbohydrates!,
        fat: fat!,
        fiber: fiber,
      ),
      secondaryNutrients: hasSecondary
          ? SecondaryNutrients(
              sugars: sugars,
              saturatedFat: saturatedFat,
              salt: salt,
            )
          : null,
    );
  }

  /// Pour 100 ml si le produit est déclaré en volume (boissons), sinon
  /// pour 100 g, la base par défaut d'Open Food Facts.
  static NutritionBasis _basis(Map<String, Object?> json) {
    final unit = _text(json['product_quantity_unit'])?.toLowerCase();
    final per = _text(json['nutrition_data_per'])?.toLowerCase();
    if (unit == 'ml' || per == '100ml') return NutritionBasis.per100ml;
    if (unit == null) {
      // Secours : quantité en texte, ex. « 330 ml », « 1,5 L », « 25 cl ».
      final quantity = _text(json['quantity'])?.toLowerCase() ?? '';
      if (RegExp(r'\d\s*(ml|cl|dl|l)\b').hasMatch(quantity)) {
        return NutritionBasis.per100ml;
      }
    }
    return NutritionBasis.per100g;
  }

  /// Nombre fini et positif ou nul ; les chaînes numériques (« 4,5 ») sont
  /// acceptées, tout le reste devient null (inconnu).
  static double? _number(Object? value) {
    final number = switch (value) {
      num n => n.toDouble(),
      String s => double.tryParse(s.trim().replaceAll(',', '.')),
      _ => null,
    };
    if (number == null || !number.isFinite || number < 0) return null;
    return number;
  }

  static double? _positive(double? value) =>
      value == null || value <= 0 ? null : value;

  static String? _text(Object? value) {
    if (value is! String) return null;
    final text = value.trim();
    return text.isEmpty ? null : text;
  }
}
