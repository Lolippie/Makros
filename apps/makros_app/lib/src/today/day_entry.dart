import 'package:makros_application/makros_application.dart';
import 'package:makros_models/models.dart';

import '../data/providers.dart';
import '../nutrients.dart';
import '../planning/plan_sheets.dart';
import '../text.dart';

/// Une ligne d'un repas : mangée (journal) ou encore prévue.
class DayEntry {
  DayEntry._({
    required this.id,
    required this.name,
    required this.items,
    required this.detail,
    required this.isDish,
    this.journal,
    this.plan,
    this.recipe,
  });

  factory DayEntry.eaten(JournalEntry entry, {Recipe? recipe}) {
    final count = entry.items.length;
    final modified =
        entry.isDish && JournalService.isModified(entry.meal, recipe);
    return DayEntry._(
      id: entry.id,
      name: entry.name,
      items: entry.items,
      detail: entry.isDish
          ? 'Plat, $count aliment${count > 1 ? 's' : ''}'
                '${modified ? ', modifié' : ''}'
          : quantityLabel(entry.item!),
      isDish: entry.isDish,
      journal: entry,
    );
  }

  factory DayEntry.planned(PlannedMeal plan, {Recipe? recipe}) {
    final lost = plan.recipeId != null && recipe == null;
    final items = [
      if (recipe != null)
        ...JournalService.servingOf(recipe, plan.recipeServings!),
      ...plan.items,
    ];
    return DayEntry._(
      id: plan.id,
      name:
          recipe?.name ??
          plan.name ??
          [for (final i in items) i.foodName].join(', '),
      items: lost ? const [] : items,
      detail: lost
          ? 'Plat supprimé, non compté'
          : plan.recipeServings != null
          ? portionsLabel(plan.recipeServings!)
          : items.length == 1
          ? quantityLabel(items.single)
          : '${items.length} aliments',
      isDish: plan.recipeId != null || plan.name != null || items.length > 1,
      plan: plan,
      recipe: recipe,
    );
  }

  final String id;
  final String name;

  /// Vide si le plat prévu a été supprimé.
  final List<MealItem> items;
  final String detail;
  final bool isDish;
  final JournalEntry? journal;

  /// Repas prévu, pas encore mangé.
  final PlannedMeal? plan;
  final Recipe? recipe;

  bool get isPlanned => plan != null;

  /// Plat prévu dont la recette n'existe plus.
  bool get isLost => items.isEmpty;

  late final nutrients = Nutrients(items);
}

/// Lignes d'un repas, dans l'ordre de saisie. Un repas prévu puis mangé
/// n'apparaît qu'une fois, à sa place d'origine.
List<DayEntry> entriesOf(
  LoggedMeals day,
  Map<String, Recipe> recipes,
  MealType type,
) {
  final plannedAt = {for (final p in day.plans) ?p.eatenMealId: p.createdAt};
  final rows = <(DateTime, DayEntry)>[
    for (final e in JournalService.entries(day.meals, type))
      (
        plannedAt[e.meal.id] ?? e.meal.createdAt,
        DayEntry.eaten(e, recipe: recipes[e.meal.recipeId]),
      ),
    for (final p in day.plans)
      if (p.type == type && !p.isEaten)
        (p.createdAt, DayEntry.planned(p, recipe: recipes[p.recipeId])),
  ];
  // sort() n'est pas stable : à date égale, l'ordre de lecture départage.
  final order = [for (var i = 0; i < rows.length; i++) i]
    ..sort((a, b) {
      final byDate = rows[a].$1.compareTo(rows[b].$1);
      return byDate != 0 ? byDate : a - b;
    });
  return [for (final i in order) rows[i].$2];
}

double kcalOf(Iterable<DayEntry> entries) =>
    entries.fold(0, (sum, e) => sum + e.nutrients.kcal);
