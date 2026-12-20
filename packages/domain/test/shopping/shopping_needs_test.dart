import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  final at = DateTime.utc(2026, 12, 20);
  final day = DateTime.utc(2026, 12, 22);
  const rice = Macros(calories: 130, protein: 2.7, carbohydrates: 28, fat: 0.3);
  const egg = Macros(
    calories: 143,
    protein: 12.6,
    carbohydrates: 0.7,
    fat: 9.5,
  );
  const milk = Macros(calories: 46, protein: 3.4, carbohydrates: 4.8, fat: 1.5);

  var n = 0;
  String newId() => 'id-${n++}';

  MealItem item(
    String foodId,
    double qty, {
    QuantityUnit unit = QuantityUnit.gram,
    double? servingSize,
    NutritionBasis basis = NutritionBasis.per100g,
    Macros macros = rice,
  }) => MealItem(
    id: newId(),
    foodId: foodId,
    foodName: foodId,
    nutritionBasis: basis,
    macrosPer100: macros,
    quantity: qty,
    unit: unit,
    servingSize: servingSize,
  );

  PlannedMeal plan(
    List<MealItem> items, {
    String? recipeId,
    double? servings,
    String? eaten,
  }) => PlannedMeal(
    id: newId(),
    userId: 'u1',
    date: day,
    type: MealType.lunch,
    recipeId: recipeId,
    recipeServings: servings,
    items: items,
    eatenMealId: eaten,
    createdAt: at,
    updatedAt: at,
  );

  PantryItem stock(
    String foodId,
    double? qty, {
    QuantityUnit? unit,
    double? servingSize,
    Macros macros = rice,
  }) => PantryItem(
    userId: 'u1',
    foodId: foodId,
    foodName: foodId,
    macrosPer100: macros,
    servingSize: servingSize,
    unit: unit,
    availableQuantity: qty,
    createdAt: at,
    updatedAt: at,
  );

  final recipe = Recipe(
    id: 'r1',
    userId: 'u1',
    name: 'Riz aux oeufs',
    ingredients: [
      item('riz', 200),
      item('oeuf', 2, unit: QuantityUnit.serving, servingSize: 50, macros: egg),
    ],
    servings: 2,
    createdAt: at,
    updatedAt: at,
  );

  group('shoppingNeeds', () {
    test('recettes à l’échelle, portions converties, cumul par aliment', () {
      final needs = shoppingNeeds(
        plans: [
          plan(const [], recipeId: 'r1', servings: 3),
          plan([item('riz', 80)]),
          plan([item('riz', 500)], eaten: 'm1'),
        ],
        recipes: {'r1': recipe},
        pantry: const [],
      );
      final byFood = {for (final x in needs.needs) x.foodId: x};
      // 200 g × 3/2 + 80 g ; le plan mangé ne compte pas.
      expect(byFood['riz']!.needed, 380);
      expect(byFood['riz']!.unit, QuantityUnit.gram);
      // 2 oeufs × 3/2 × 50 g.
      expect(byFood['oeuf']!.needed, 150);
      expect(byFood['oeuf']!.unit, QuantityUnit.gram);
    });

    test('garde-manger déduit, arrondi au-dessus de 5 g', () {
      final needs = shoppingNeeds(
        plans: [
          plan([item('riz', 383)]),
        ],
        recipes: const {},
        pantry: [stock('riz', 100)],
      );
      expect(needs.needs.single.toBuy, 285);
      final enough = shoppingNeeds(
        plans: [
          plan([item('riz', 80)]),
        ],
        recipes: const {},
        pantry: [stock('riz', 100)],
      );
      expect(enough.toBuy, isEmpty);
    });

    test('stock sans quantité : considéré suffisant et signalé', () {
      final needs = shoppingNeeds(
        plans: [
          plan([item('riz', 80)]),
        ],
        recipes: const {},
        pantry: [stock('riz', null)],
      );
      expect(needs.needs.single.assumedCovered, isTrue);
      expect(needs.toBuy, isEmpty);
    });

    test('stock en portions comparé en grammes', () {
      final needs = shoppingNeeds(
        plans: [
          plan([item('oeuf', 200, macros: egg)]),
        ],
        recipes: const {},
        pantry: [
          stock(
            'oeuf',
            2,
            unit: QuantityUnit.serving,
            servingSize: 50,
            macros: egg,
          ),
        ],
      );
      expect(needs.needs.single.available, 100);
      expect(needs.needs.single.toBuy, 100);
    });

    test('ml jamais convertis en g ; recette introuvable signalée', () {
      final needs = shoppingNeeds(
        plans: [
          plan([
            item(
              'lait',
              250,
              unit: QuantityUnit.milliliter,
              basis: NutritionBasis.per100ml,
              macros: milk,
            ),
          ]),
          plan(const [], recipeId: 'absente', servings: 1),
        ],
        recipes: const {},
        pantry: const [],
      );
      expect(needs.needs.single.unit, QuantityUnit.milliliter);
      expect(needs.unresolvedPlanIds, hasLength(1));
    });

    test('liste générée : articles à acheter avec valeurs figées', () {
      final needs = shoppingNeeds(
        plans: [
          plan([item('riz', 80)]),
        ],
        recipes: const {},
        pantry: const [],
      );
      final list = shoppingListFromNeeds(
        id: 'l1',
        userId: 'u1',
        name: 'Semaine 52',
        fromDate: day,
        toDate: day,
        needs: needs,
        newId: newId,
        now: at,
      );
      final article = list.items.single;
      expect(article.foodId, 'riz');
      expect(article.quantity, 80);
      expect(article.macrosPer100, rice);
      expect(article.status, ShoppingItemStatus.toBuy);
    });
  });

  group('putAwayPurchases', () {
    ShoppingItem article(
      String foodId,
      double? qty, {
      QuantityUnit? unit = QuantityUnit.gram,
      ShoppingItemStatus status = ShoppingItemStatus.purchased,
      DateTime? added,
    }) => ShoppingItem(
      id: newId(),
      shoppingListId: 'l1',
      foodId: foodId,
      name: foodId,
      macrosPer100: rice,
      quantity: qty,
      unit: qty == null ? null : unit,
      status: status,
      addedToPantryAt: added,
      createdAt: at,
      updatedAt: at,
    );

    test('ajoute au stock, crée les absents, ignore le reste', () {
      final result = putAwayPurchases(
        userId: 'u1',
        items: [
          article('riz', 500),
          article('pates', 250),
          article('quinoa', 100, status: ShoppingItemStatus.toBuy),
          article('lentilles', 100, added: at),
          ShoppingItem(
            id: 'free',
            shoppingListId: 'l1',
            name: 'Sel',
            status: ShoppingItemStatus.purchased,
            createdAt: at,
            updatedAt: at,
          ),
        ],
        pantry: [stock('riz', 100)],
        now: at,
      );
      final byFood = {for (final p in result) p.foodId: p};
      expect(byFood.keys, unorderedEquals(['riz', 'pates']));
      expect(byFood['riz']!.availableQuantity, 600);
      expect(byFood['pates']!.availableQuantity, 250);
    });

    test('quantité inconnue : stock inconnu, jamais inventé', () {
      final result = putAwayPurchases(
        userId: 'u1',
        items: [article('riz', null)],
        pantry: [stock('riz', 100)],
        now: at,
      );
      expect(result.single.availableQuantity, isNull);
    });
  });
}
