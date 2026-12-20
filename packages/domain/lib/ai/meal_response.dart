import 'dart:convert';

import 'package:makros_models/models.dart';

import 'meal_prompt.dart';

enum IngredientRole { protein, carb, fat, vegetable, other }

class AiIngredient {
  const AiIngredient({
    required this.name,
    required this.pantryFoodId,
    required this.role,
    required this.approxQuantity,
    required this.unit,
    required this.adjustable,
  });

  final String name;

  /// Identifiant du garde-manger, vérifié : null si l'IA en a cité un
  /// inexistant.
  final String? pantryFoodId;
  final IngredientRole role;
  final double approxQuantity;

  /// g → gram, ml → milliliter, piece → serving.
  final QuantityUnit unit;

  /// true : quantité ajustée par le solveur ; false : quantité fixe.
  final bool adjustable;
}

class AiMealProposal {
  const AiMealProposal({
    required this.date,
    required this.type,
    required this.name,
    required this.servings,
    required this.prepMinutes,
    required this.ingredients,
    required this.steps,
  });

  final DateTime date;
  final MealType type;
  final String name;
  final int servings;
  final int prepMinutes;
  final List<AiIngredient> ingredients;
  final List<String> steps;

  String get slot => slotKey(date, type);
}

class AiShoppingEntry {
  const AiShoppingEntry(this.name, this.approxQuantity, this.unit);

  final String name;
  final double approxQuantity;
  final QuantityUnit unit;
}

enum RejectionReason {
  /// Créneau non demandé.
  unrequestedSlot,

  /// Second repas pour un même créneau.
  duplicateSlot,

  /// Contient un allergène déclaré (filtre côté app).
  allergen,

  /// Repas mal formé (champ manquant ou invalide).
  invalid,
}

class AiRejection {
  const AiRejection(this.reason, this.detail);

  final RejectionReason reason;
  final String detail;
}

class AiMealPlan {
  const AiMealPlan({
    required this.meals,
    required this.shoppingList,
    required this.notes,
    required this.rejected,
    required this.missingSlots,
  });

  /// Repas retenus, un par créneau demandé.
  final List<AiMealProposal> meals;
  final List<AiShoppingEntry> shoppingList;
  final List<String> notes;

  /// Repas écartés par la validation, avec la raison.
  final List<AiRejection> rejected;

  /// Créneaux demandés restés sans repas valide (clés `AAAA-MM-JJ|type`).
  final List<String> missingSlots;
}

/// Réponse inutilisable (pas du JSON, structure absente) : à signaler, ou à
/// redemander une fois. Jamais corrigée « au mieux ».
class AiResponseException implements Exception {
  const AiResponseException(this.message);

  final String message;

  @override
  String toString() => 'Réponse IA invalide : $message';
}

/// Analyse et valide la réponse de l'IA (docs/ia/prompt-repas.md).
///
/// - Structure invalide → [AiResponseException].
/// - Repas d'un créneau non demandé, en double, mal formé ou contenant un
///   allergène → écarté et listé dans [AiMealPlan.rejected].
/// - `pantryFoodId` inconnu du garde-manger → remplacé par null.
AiMealPlan parseMealPlan(
  String raw, {
  required List<MealSlot> slots,
  required List<PantryItem> pantry,
  MealPreferences? preferences,
}) {
  final root = _decode(raw);
  final meals = root['meals'];
  if (meals is! List) throw const AiResponseException('« meals » absent.');

  final requested = {for (final s in slots) s.key};
  final pantryIds = {for (final p in pantry) p.foodId};
  final allergens = allergenKeywords(preferences?.allergies ?? const []);
  final kept = <String, AiMealProposal>{};
  final rejected = <AiRejection>[];

  for (final entry in meals) {
    final AiMealProposal meal;
    try {
      meal = _meal(entry, pantryIds);
    } on FormatException catch (e) {
      rejected.add(AiRejection(RejectionReason.invalid, e.message));
      continue;
    }
    if (!requested.contains(meal.slot)) {
      rejected.add(AiRejection(RejectionReason.unrequestedSlot, meal.slot));
      continue;
    }
    if (kept.containsKey(meal.slot)) {
      rejected.add(AiRejection(RejectionReason.duplicateSlot, meal.slot));
      continue;
    }
    final hit = _allergenIn(meal, allergens);
    if (hit != null) {
      rejected.add(
        AiRejection(RejectionReason.allergen, '${meal.name} : $hit'),
      );
      continue;
    }
    kept[meal.slot] = meal;
  }

  return AiMealPlan(
    meals: [
      for (final s in slots)
        if (kept[s.key] != null) kept[s.key]!,
    ],
    shoppingList: _shopping(root['shoppingList']),
    notes: [
      for (final n in (root['notes'] is List ? root['notes'] as List : []))
        if (n is String && n.trim().isNotEmpty) n.trim(),
    ],
    rejected: rejected,
    missingSlots: [
      for (final s in slots)
        if (!kept.containsKey(s.key)) s.key,
    ],
  );
}

/// Mots-clés d'allergènes, normalisés (minuscules, sans accents), avec les
/// familles courantes. Filet de sécurité, pas une liste exhaustive : la
/// consigne donnée à l'IA reste la première protection.
Set<String> allergenKeywords(List<String> allergies) {
  final out = <String>{};
  for (final allergy in allergies) {
    final key = normalizeFoodText(allergy);
    if (key.isEmpty) continue;
    out.add(key);
    for (final family in _families.entries) {
      if (family.value.contains(key) || family.key == key) {
        out.addAll(family.value);
      }
    }
  }
  return out;
}

/// Minuscules, sans accents ni ligatures, espaces simples.
String normalizeFoodText(String text) {
  var s = text.toLowerCase().replaceAll('œ', 'oe').replaceAll('æ', 'ae');
  const accents = {
    'à': 'a',
    'â': 'a',
    'ä': 'a',
    'á': 'a',
    'ç': 'c',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'î': 'i',
    'ï': 'i',
    'í': 'i',
    'ô': 'o',
    'ö': 'o',
    'ó': 'o',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ú': 'u',
    'ÿ': 'y',
    'ñ': 'n',
  };
  accents.forEach((from, to) => s = s.replaceAll(from, to));
  return s.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

const _families = {
  'arachide': {'arachide', 'arachides', 'cacahuete', 'cacahuetes', 'peanut'},
  'lactose': {
    'lactose',
    'lait',
    'fromage',
    'beurre',
    'creme',
    'yaourt',
    'yogourt',
    'mozzarella',
    'parmesan',
    'emmental',
    'ricotta',
    'mascarpone',
    'skyr',
  },
  'gluten': {
    'gluten',
    'ble',
    'farine',
    'pates',
    'pate',
    'pain',
    'orge',
    'seigle',
    'semoule',
    'couscous',
    'boulgour',
    'epeautre',
    'chapelure',
    'tortilla',
  },
  'oeuf': {'oeuf', 'oeufs', 'mayonnaise'},
  'poisson': {
    'poisson',
    'saumon',
    'thon',
    'cabillaud',
    'colin',
    'sardine',
    'maquereau',
    'truite',
    'anchois',
  },
  'crustaces': {
    'crustace',
    'crustaces',
    'crevette',
    'crevettes',
    'crabe',
    'homard',
    'langoustine',
    'gambas',
  },
  'fruits a coque': {
    'fruits a coque',
    'noix',
    'amande',
    'amandes',
    'noisette',
    'noisettes',
    'cajou',
    'pistache',
    'pistaches',
    'pecan',
    'macadamia',
  },
  'soja': {'soja', 'tofu', 'tempeh', 'edamame'},
  'sesame': {'sesame', 'tahini', 'tahin'},
};

String? _allergenIn(AiMealProposal meal, Set<String> allergens) {
  if (allergens.isEmpty) return null;
  for (final text in [meal.name, for (final i in meal.ingredients) i.name]) {
    final words = ' ${normalizeFoodText(text)} ';
    for (final a in allergens) {
      if (words.contains(' $a ')) return a;
    }
  }
  return null;
}

Map<String, Object?> _decode(String raw) {
  var text = raw.trim();
  // Certains modèles entourent le JSON d'un bloc ```json … ```.
  final fenced = RegExp(r'^```(?:json)?\s*([\s\S]*?)\s*```$').firstMatch(text);
  if (fenced != null) text = fenced.group(1)!;
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    throw const AiResponseException('pas du JSON.');
  }
  if (decoded is! Map<String, Object?>) {
    throw const AiResponseException('objet JSON attendu.');
  }
  return decoded;
}

AiMealProposal _meal(Object? entry, Set<String> pantryIds) {
  if (entry is! Map<String, Object?>) {
    throw const FormatException('repas : objet attendu');
  }
  final date = DateTime.tryParse(_string(entry, 'date'));
  if (date == null) throw const FormatException('date invalide');
  final type = MealType.values.asNameMap()[_string(entry, 'mealType')];
  if (type == null) throw const FormatException('mealType invalide');
  final ingredients = entry['ingredients'];
  if (ingredients is! List || ingredients.isEmpty) {
    throw const FormatException('ingrédients absents');
  }
  final steps = entry['steps'];
  return AiMealProposal(
    date: DateTime.utc(date.year, date.month, date.day),
    type: type,
    name: _string(entry, 'name'),
    servings: _int(entry, 'servings', min: 1),
    prepMinutes: _int(entry, 'prepMinutes', min: 0),
    ingredients: [for (final i in ingredients) _ingredient(i, pantryIds)],
    steps: [
      if (steps is List)
        for (final s in steps)
          if (s is String && s.trim().isNotEmpty) s.trim(),
    ],
  );
}

AiIngredient _ingredient(Object? entry, Set<String> pantryIds) {
  if (entry is! Map<String, Object?>) {
    throw const FormatException('ingrédient : objet attendu');
  }
  final role = IngredientRole.values.asNameMap()[_string(entry, 'role')];
  if (role == null) throw const FormatException('role invalide');
  final quantity = entry['approxQuantity'];
  if (quantity is! num || !quantity.isFinite || quantity <= 0) {
    throw const FormatException('approxQuantity invalide');
  }
  final adjustable = entry['adjustable'];
  if (adjustable is! bool) throw const FormatException('adjustable invalide');
  final id = entry['pantryFoodId'];
  return AiIngredient(
    name: _string(entry, 'name'),
    pantryFoodId: id is String && pantryIds.contains(id) ? id : null,
    role: role,
    approxQuantity: quantity.toDouble(),
    unit: _unit(entry['unit']),
    adjustable: adjustable,
  );
}

List<AiShoppingEntry> _shopping(Object? value) => [
  if (value is List)
    for (final e in value)
      if (e is Map<String, Object?> &&
          e['name'] is String &&
          (e['name']! as String).trim().isNotEmpty &&
          e['approxQuantity'] is num)
        AiShoppingEntry(
          (e['name']! as String).trim(),
          (e['approxQuantity']! as num).toDouble(),
          _unitOr(e['unit'], QuantityUnit.gram),
        ),
];

String _string(Map<String, Object?> m, String key) {
  final v = m[key];
  if (v is! String || v.trim().isEmpty) {
    throw FormatException('$key manquant');
  }
  return v.trim();
}

int _int(Map<String, Object?> m, String key, {required int min}) {
  final v = m[key];
  if (v is! num || v != v.roundToDouble() || v < min) {
    throw FormatException('$key invalide');
  }
  return v.toInt();
}

QuantityUnit _unit(Object? v) => switch (v) {
  'g' => QuantityUnit.gram,
  'ml' => QuantityUnit.milliliter,
  'piece' => QuantityUnit.serving,
  _ => throw const FormatException('unit invalide'),
};

QuantityUnit _unitOr(Object? v, QuantityUnit fallback) {
  try {
    return _unit(v);
  } on FormatException {
    return fallback;
  }
}
