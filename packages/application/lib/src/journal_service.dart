import 'package:makros_core/makros_core.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';

/// Une ligne du journal : un plat entier, ou un aliment seul.
class JournalEntry {
  const JournalEntry.dish(this.meal) : item = null;
  const JournalEntry.food(this.meal, MealItem this.item);

  final Meal meal;

  /// L'aliment seul ; null pour un plat.
  final MealItem? item;

  bool get isDish => item == null;
  String get id => item?.id ?? meal.id;
  String get name => item?.foodName ?? meal.name ?? 'Plat';
  List<MealItem> get items => item == null ? meal.items : [item!];
}

/// Annule une action du journal.
typedef JournalUndo = Future<void> Function();

/// Journal du jour : ajouter, modifier et retirer des plats ou des aliments.
///
/// Un plat est un [Meal] nommé (copie d'une recette) ; les aliments seuls
/// d'un même repas partagent un [Meal] sans nom. Modifier un plat du journal
/// ne touche jamais la recette d'origine.
class JournalService {
  JournalService({
    required this.meals,
    required this.newId,
    this.clock = systemClock,
  });

  final MealRepository meals;
  final String Function() newId;
  final Clock clock;

  /// Lignes de [journal] pour un repas, dans l'ordre de saisie.
  static List<JournalEntry> entries(List<Meal> journal, MealType type) {
    final ofType = [
      for (final m in journal)
        if (m.type == type) m,
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return [
      for (final meal in ofType)
        if (_isDish(meal))
          JournalEntry.dish(meal)
        else
          for (final item in meal.items) JournalEntry.food(meal, item),
    ];
  }

  /// Ingrédients de [servings] portions de [recipe].
  static List<MealItem> servingOf(Recipe recipe, [double servings = 1]) => [
    for (final i in recipe.ingredients)
      withQuantity(i, i.quantity * servings / recipe.servings),
  ];

  /// Même aliment, autre quantité (et autre identifiant si [id]).
  static MealItem withQuantity(MealItem item, double quantity, {String? id}) =>
      MealItem(
        id: id ?? item.id,
        foodId: item.foodId,
        foodName: item.foodName,
        nutritionBasis: item.nutritionBasis,
        macrosPer100: item.macrosPer100,
        quantity: quantity,
        unit: item.unit,
        servingSize: item.servingSize,
        secondaryPer100: item.secondaryPer100,
      );

  /// Vrai si le plat du journal n'a plus les aliments ou les quantités de sa
  /// recette. Un plat jamais réenregistré n'est pas « modifié », même si la
  /// recette a changé depuis.
  static bool isModified(Meal meal, Recipe? recipe) {
    if (recipe == null || meal.createdAt == meal.updatedAt) return false;
    final origin = servingOf(recipe);
    if (origin.length != meal.items.length) return true;
    for (final (i, item) in meal.items.indexed) {
      if (item.foodId != origin[i].foodId ||
          (item.quantity - origin[i].quantity).abs() > 0.001) {
        return true;
      }
    }
    return false;
  }

  /// Ajoute [servings] portions de [recipe] au repas.
  Future<JournalUndo> addRecipe(
    Recipe recipe, {
    required DateTime date,
    required MealType type,
    double servings = 1,
  }) async {
    if (recipe.ingredients.isEmpty) {
      throw ArgumentError('Plat sans aliment : ${recipe.id}.');
    }
    final now = clock();
    final meal = Meal(
      id: newId(),
      userId: recipe.userId,
      date: civilDay(date),
      type: type,
      recipeId: recipe.id,
      name: recipe.name,
      items: [
        for (final i in servingOf(recipe, servings))
          withQuantity(i, i.quantity, id: newId()),
      ],
      createdAt: now,
      updatedAt: now,
    );
    await meals.saveMeal(meal);
    return () => meals.deleteMeal(meal.id);
  }

  /// Ajoute des aliments seuls au repas.
  Future<JournalUndo> addFoods(
    String userId,
    List<MealItem> items, {
    required DateTime date,
    required MealType type,
  }) async {
    _check(items);
    final now = clock();
    final added = [
      for (final i in items) withQuantity(i, i.quantity, id: newId()),
    ];
    final existing = (await meals.mealsOn(
      userId,
      date,
    )).where((m) => m.type == type && !_isDish(m)).firstOrNull;
    final meal =
        existing ??
        Meal(
          id: newId(),
          userId: userId,
          date: civilDay(date),
          type: type,
          items: const [],
          createdAt: now,
          updatedAt: now,
        );
    await meals.saveMeal(_withItems(meal, [...meal.items, ...added]));
    final ids = {for (final i in added) i.id};
    return () => _removeItems(meal, ids);
  }

  /// Remplace le contenu d'un plat, ou la quantité d'un aliment seul.
  Future<JournalUndo> update(JournalEntry entry, List<MealItem> items) async {
    _check(items);
    if (!entry.isDish && (items.length != 1 || items.single.id != entry.id)) {
      throw ArgumentError('Un aliment seul ne change que de quantité.');
    }
    await _write(entry, items);
    return () => _write(entry, entry.items);
  }

  /// Retire une ligne du journal.
  Future<JournalUndo> remove(JournalEntry entry) async {
    if (entry.isDish) {
      await meals.deleteMeal(entry.meal.id);
      return () => meals.saveMeal(entry.meal);
    }
    final position = entry.meal.items.indexWhere((i) => i.id == entry.id);
    await _removeItems(entry.meal, {entry.id});
    return () async {
      final items = [...?(await _current(entry.meal))?.items];
      items.insert(position.clamp(0, items.length), entry.item!);
      await meals.saveMeal(_withItems(entry.meal, items));
    };
  }

  Future<void> _write(JournalEntry entry, List<MealItem> items) async {
    if (entry.isDish) {
      return meals.saveMeal(_withItems(entry.meal, items));
    }
    // Relu en base : le repas a pu recevoir d'autres aliments entre-temps.
    final current = await _current(entry.meal);
    if (current == null) return;
    await meals.saveMeal(
      _withItems(current, [
        for (final i in current.items) i.id == entry.id ? items.single : i,
      ]),
    );
  }

  Future<void> _removeItems(Meal meal, Set<String> ids) async {
    final current = await _current(meal);
    if (current == null) return;
    final kept = [
      for (final i in current.items)
        if (!ids.contains(i.id)) i,
    ];
    if (kept.isEmpty) return meals.deleteMeal(meal.id);
    await meals.saveMeal(_withItems(current, kept));
  }

  Future<Meal?> _current(Meal meal) async => (await meals.mealsOn(
    meal.userId,
    meal.date,
  )).where((m) => m.id == meal.id).firstOrNull;

  static bool _isDish(Meal meal) => meal.recipeId != null || meal.name != null;

  static void _check(List<MealItem> items) {
    if (items.isEmpty ||
        items.any((i) => !i.quantity.isFinite || i.quantity <= 0)) {
      throw ArgumentError('Quantité manquante ou aucun aliment.');
    }
  }

  static Meal _withItems(Meal meal, List<MealItem> items) => Meal(
    id: meal.id,
    userId: meal.userId,
    date: meal.date,
    type: meal.type,
    recipeId: meal.recipeId,
    name: meal.name,
    items: items,
    createdAt: meal.createdAt,
    updatedAt: meal.updatedAt,
  );
}
