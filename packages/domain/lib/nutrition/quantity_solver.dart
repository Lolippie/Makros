import 'dart:math' as math;

import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

import 'planned_meals.dart';

/// Réglages du solveur de quantités (décisions du 20 décembre 2026).
class QuantitySolverConfig {
  const QuantitySolverConfig({
    this.proteinWeight = 8,
    this.caloriesWeight = 4,
    this.carbohydratesWeight = 1,
    this.fatWeight = 1,
    this.defaultMaxBaseQuantity = 400,
    this.baseStep = 5,
    this.servingStep = 0.5,
    this.tolerance = 0.10,
  });

  /// Priorités : protéines, puis calories ; glucides et lipides s'ajustent.
  final double proteinWeight;
  final double caloriesWeight;
  final double carbohydratesWeight;
  final double fatWeight;

  /// Plafond par aliment sans quantité disponible connue (g ou ml) : évite
  /// les propositions irréalistes (600 g de brocoli).
  final double defaultMaxBaseQuantity;

  /// Arrondi : 5 g / 5 ml, demi-portion pour les aliments en portions.
  final double baseStep;
  final double servingStep;

  /// Écart relatif accepté sur les protéines et les calories pour
  /// [SolverStatus.onTarget].
  final double tolerance;
}

/// Aliment proposé au solveur, avec ses bornes dans son unité de compte.
class SolverIngredient {
  SolverIngredient({
    required this.foodId,
    required this.foodName,
    this.nutritionBasis = NutritionBasis.per100g,
    required this.macrosPer100,
    QuantityUnit? unit,
    this.servingSize,
    this.min = 0,
    required this.max,
    this.secondaryPer100,
  }) : unit = unit ?? nutritionBasis.unit {
    if (this.unit == QuantityUnit.serving &&
        !(servingSize != null && servingSize! > 0)) {
      throw ArgumentError('Portion sans taille connue : $foodId.');
    }
    if (!(min >= 0 && max >= min && max.isFinite)) {
      throw ArgumentError('Bornes invalides pour $foodId : [$min, $max].');
    }
  }

  /// Depuis le garde-manger : plafonné par la quantité disponible si elle
  /// est connue, sinon par [QuantitySolverConfig.defaultMaxBaseQuantity].
  factory SolverIngredient.fromPantry(
    PantryItem item, {
    double min = 0,
    double? max,
    QuantitySolverConfig config = const QuantitySolverConfig(),
  }) {
    final unitSize = item.unit == QuantityUnit.serving ? item.servingSize! : 1;
    final cap =
        item.availableQuantity ?? config.defaultMaxBaseQuantity / unitSize;
    return SolverIngredient(
      foodId: item.foodId,
      foodName: item.foodName,
      nutritionBasis: item.nutritionBasis,
      macrosPer100: item.macrosPer100,
      unit: item.unit,
      servingSize: item.servingSize,
      min: min,
      max: math.max(min, max == null ? cap : math.min(max, cap)),
    );
  }

  final String foodId;
  final String foodName;
  final NutritionBasis nutritionBasis;
  final Macros macrosPer100;
  final QuantityUnit unit;
  final double? servingSize;

  /// Sucres, graisses saturées et sel pour 100 (copie figée), recopiés dans
  /// le repas prévu.
  final SecondaryNutrients? secondaryPer100;

  /// Bornes dans [unit] (g, ml ou portions).
  final double min;
  final double max;

  double get _unitSize => unit == QuantityUnit.serving ? servingSize! : 1;

  /// Macros d'une unité de compte (1 g, 1 ml ou 1 portion).
  Macros get macrosPerUnit => macrosPer100 * (_unitSize / 100);
}

class SolvedQuantity {
  const SolvedQuantity(this.ingredient, this.quantity);

  final SolverIngredient ingredient;

  /// Quantité arrondie dans l'unité de l'ingrédient ; 0 = non utilisé.
  final double quantity;

  Macros get macros => ingredient.macrosPerUnit * quantity;
}

enum SolverStatus {
  /// Protéines et calories dans la tolérance.
  onTarget,

  /// Meilleure combinaison possible, mais hors tolérance (ingrédients ou
  /// quantités disponibles insuffisants, ou trop riches).
  approximate,

  /// Rien à combler : la cible du repas est déjà atteinte.
  nothingLeft,
}

class QuantitySolverResult {
  const QuantitySolverResult({
    required this.target,
    required this.quantities,
    required this.status,
  });

  final Macros target;
  final List<SolvedQuantity> quantities;
  final SolverStatus status;

  Macros get achieved =>
      quantities.fold(Macros.zero, (sum, q) => sum + q.macros);

  /// Écart obtenu − cible.
  NutritionVariance get variance =>
      NutritionVariance(target: target, consumed: achieved);

  /// Ingrédients à mettre dans le repas prévu (quantités nulles exclues).
  List<MealItem> toMealItems(String Function() newItemId) => [
    for (final q in quantities)
      if (q.quantity > 0)
        MealItem(
          id: newItemId(),
          foodId: q.ingredient.foodId,
          foodName: q.ingredient.foodName,
          nutritionBasis: q.ingredient.nutritionBasis,
          macrosPer100: q.ingredient.macrosPer100,
          quantity: q.quantity,
          unit: q.ingredient.unit,
          servingSize: q.ingredient.servingSize,
          secondaryPer100: q.ingredient.secondaryPer100,
        ),
  ];
}

/// Quantités qui approchent au mieux [target] avec [ingredients].
///
/// Moindres carrés bornés et pondérés (protéines, puis calories), résolus
/// par descente par coordonnées, puis arrondi au pas et recherche locale.
/// Déterministe. Les fibres ne sont pas visées. Le solveur ne propose
/// jamais plus que la cible demandée ne le justifie : une cible nulle donne
/// les quantités minimales.
QuantitySolverResult solveQuantities({
  required Macros target,
  required List<SolverIngredient> ingredients,
  QuantitySolverConfig config = const QuantitySolverConfig(),
}) {
  final goal = Macros(
    calories: math.max(0, target.calories),
    protein: math.max(0, target.protein),
    carbohydrates: math.max(0, target.carbohydrates),
    fat: math.max(0, target.fat),
  );
  final problem = _Problem(goal, ingredients, config);
  if (goal.calories <= 0 || ingredients.isEmpty) {
    return QuantitySolverResult(
      target: goal,
      quantities: [
        for (final (i, ing) in ingredients.indexed)
          SolvedQuantity(ing, problem.roundedMin(i)),
      ],
      status: SolverStatus.nothingLeft,
    );
  }

  final x = problem.continuous();
  problem.roundAndRefine(x);
  final result = QuantitySolverResult(
    target: goal,
    quantities: [
      for (final (i, ing) in ingredients.indexed) SolvedQuantity(ing, x[i]),
    ],
    status: SolverStatus.approximate,
  );
  final achieved = result.achieved;
  bool close(double got, double want) =>
      (got - want).abs() <= config.tolerance * want;
  final onTarget =
      close(achieved.protein, goal.protein) &&
      close(achieved.calories, goal.calories);
  return onTarget
      ? QuantitySolverResult(
          target: goal,
          quantities: result.quantities,
          status: SolverStatus.onTarget,
        )
      : result;
}

/// Reste du jour pour le repas à composer : cible figée − journal − autres
/// repas prévus non encore mangés, multiplié par [share] (ex. 0,5 pour la
/// moitié du reste). Null sans cible ou pour un jour invalide (règle A2).
/// Chaque macro est ramenée à 0 au minimum.
({Macros macros, List<String> unresolvedPlanIds})? remainingForDay({
  required DailyTargetSnapshot? target,
  required List<Meal> eaten,
  required List<PlannedMeal> plans,
  required Map<String, Recipe> recipes,
  String? excludePlanId,
  double share = 1,
}) {
  final goal = target?.target;
  if (goal == null) return null;
  if (!(share > 0 && share <= 1)) {
    throw ArgumentError.value(share, 'share');
  }
  for (final meal in eaten) {
    if (civilDay(meal.date) != target!.date) {
      throw ArgumentError('Repas ${meal.id} hors du jour.');
    }
  }
  final day = planDay(
    date: target!.date,
    // Un plan mangé est déjà dans le journal : ne pas le compter deux fois.
    plans: [
      for (final p in plans)
        if (!p.isEaten && p.id != excludePlanId) p,
    ],
    recipes: recipes,
  );
  final used = eaten.fold(day.planned, (sum, m) => sum + m.totalMacros);
  double left(double want, double got) => math.max(0, want - got) * share;
  return (
    macros: Macros(
      calories: left(goal.calories, used.calories),
      protein: left(goal.protein, used.protein),
      carbohydrates: left(goal.carbohydrates, used.carbohydrates),
      fat: left(goal.fat, used.fat),
    ),
    unresolvedPlanIds: day.unresolvedPlanIds,
  );
}

class _Problem {
  _Problem(Macros goal, this.ingredients, this.config)
    : _targets = [goal.protein, goal.calories, goal.carbohydrates, goal.fat] {
    final scales = [
      math.max(goal.protein, 10.0),
      math.max(goal.calories, 100.0),
      math.max(goal.carbohydrates, 10.0),
      math.max(goal.fat, 5.0),
    ];
    final weights = [
      config.proteinWeight,
      config.caloriesWeight,
      config.carbohydratesWeight,
      config.fatWeight,
    ];
    _w = [for (var k = 0; k < 4; k++) weights[k] / (scales[k] * scales[k])];
    _a = [
      for (final ing in ingredients)
        () {
          final m = ing.macrosPerUnit;
          return [m.protein, m.calories, m.carbohydrates, m.fat];
        }(),
    ];
  }

  final List<SolverIngredient> ingredients;
  final QuantitySolverConfig config;
  final List<double> _targets;
  late final List<double> _w;
  late final List<List<double>> _a;

  double _step(int i) => ingredients[i].unit == QuantityUnit.serving
      ? config.servingStep
      : config.baseStep;

  double _lowest(int i) {
    final step = _step(i);
    return (ingredients[i].min / step).ceil() * step;
  }

  double _highest(int i) {
    final step = _step(i);
    final top = (ingredients[i].max / step).floor() * step;
    // Bornes entre deux pas : on garde le maximum autorisé.
    return math.max(top, math.min(_lowest(i), ingredients[i].max));
  }

  double roundedMin(int i) => math.min(_lowest(i), ingredients[i].max);

  double objective(List<double> x) {
    var total = 0.0;
    for (var k = 0; k < 4; k++) {
      var r = -_targets[k];
      for (var i = 0; i < x.length; i++) {
        r += _a[i][k] * x[i];
      }
      total += _w[k] * r * r;
    }
    return total;
  }

  /// Minimum continu par descente par coordonnées (problème convexe).
  List<double> continuous() {
    final n = ingredients.length;
    final x = [for (final ing in ingredients) ing.min];
    final r = List<double>.generate(4, (k) {
      var v = -_targets[k];
      for (var i = 0; i < n; i++) {
        v += _a[i][k] * x[i];
      }
      return v;
    });
    for (var sweep = 0; sweep < 2000; sweep++) {
      var moved = 0.0;
      for (var i = 0; i < n; i++) {
        var g = 0.0;
        var h = 0.0;
        for (var k = 0; k < 4; k++) {
          g += _w[k] * _a[i][k] * r[k];
          h += _w[k] * _a[i][k] * _a[i][k];
        }
        if (h <= 0) continue;
        final next = (x[i] - g / h).clamp(
          ingredients[i].min,
          ingredients[i].max,
        );
        final delta = next - x[i];
        if (delta == 0) continue;
        x[i] = next;
        for (var k = 0; k < 4; k++) {
          r[k] += _a[i][k] * delta;
        }
        moved = math.max(moved, delta.abs() / _step(i));
      }
      if (moved < 1e-6) break;
    }
    return x;
  }

  /// Arrondi au pas, puis ±1 pas tant que l'objectif baisse.
  void roundAndRefine(List<double> x) {
    for (var i = 0; i < x.length; i++) {
      final step = _step(i);
      x[i] = ((x[i] / step).round() * step).clamp(_lowest(i), _highest(i));
    }
    var best = objective(x);
    for (var pass = 0; pass < 200; pass++) {
      var improved = false;
      for (var i = 0; i < x.length; i++) {
        for (final direction in const [1, -1]) {
          final candidate = x[i] + direction * _step(i);
          if (candidate < _lowest(i) - 1e-9 || candidate > _highest(i) + 1e-9) {
            continue;
          }
          final previous = x[i];
          x[i] = candidate;
          final value = objective(x);
          if (value < best - 1e-12) {
            best = value;
            improved = true;
          } else {
            x[i] = previous;
          }
        }
      }
      if (!improved) break;
    }
  }
}
