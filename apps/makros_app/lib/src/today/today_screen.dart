import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_models/models.dart';

import '../data/providers.dart';
import '../foods/add_food.dart';
import '../foods/food_picker.dart';
import '../foods/items_editor.dart';
import '../goals/goal_flow.dart';
import '../nutrients.dart';
import '../recipes/recipe_picker.dart';
import '../text.dart';
import '../theme.dart';
import '../widgets/page_frame.dart';
import '../widgets/sheet.dart';
import 'calorie_card.dart';
import 'meal_card.dart';
import 'quick_add.dart';

class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  var _open = false;

  /// Repas d'où vient la demande ; sinon, demandé avant d'ajouter.
  MealType? _type;

  void _toggle([MealType? type]) => setState(() {
    _open = !_open;
    _type = _open ? type : null;
  });

  Future<void> _choose(QuickChoice choice) async {
    final type = _type;
    _toggle();
    switch (choice) {
      case QuickChoice.scan:
        final food = await scanFood(context, ref);
        if (food != null && mounted) await _addQuantities(type, [food]);
      case QuickChoice.food:
        await _addFoods(type);
      case QuickChoice.dish:
        await _addDish(type);
    }
  }

  Future<void> _addFoods(MealType? type) async {
    final foods = await openFoodPicker(
      context,
      subtitle: 'Coche ce que tu as mangé, puis règle les quantités.',
    );
    if (foods == null || !mounted) return;
    await _addQuantities(type, foods);
  }

  Future<void> _addQuantities(MealType? type, List<Food> foods) async {
    final result = await openSheet<ItemsResult>(
      context,
      ItemsEditor(
        title: 'Quantités',
        subtitle: 'Indique ce que tu as mangé.',
        items: [for (final f in foods) newItem(f)],
        asksMeal: type == null,
        saveLabel: type == null ? 'Choisir le repas' : 'Ajouter',
      ),
    );
    if (result == null || !mounted) return;
    final journal = ref.read(journalServiceProvider);
    final userId = ref.read(userIdProvider);
    final date = ref.read(todayProvider);
    final count = result.items.length;
    final meal = type ?? result.type!;
    await _run(
      '${count > 1 ? '$count aliments ajoutés' : 'Aliment ajouté'} '
      '${meal.destination}',
      () => journal.addFoods(userId, result.items, date: date, type: meal),
    );
  }

  Future<void> _addDish(MealType? type) async {
    final choice = await openSheet<RecipeChoice>(
      context,
      RecipePicker(type: type),
    );
    if (choice == null || !mounted) return;
    final journal = ref.read(journalServiceProvider);
    final date = ref.read(todayProvider);
    await _run(
      'Plat ajouté ${choice.type.destination}',
      () => journal.addRecipe(choice.recipe, date: date, type: choice.type),
    );
  }

  Future<void> _edit(JournalEntry entry) async {
    final result = await openSheet<ItemsResult>(
      context,
      ItemsEditor(
        title: entry.name,
        subtitle: entry.isDish
            ? 'Copie ${entry.meal.type.ownership} seulement. Ton plat '
                  'enregistré reste identique.'
            : 'Change la quantité mangée.',
        items: entry.items,
        canChangeList: entry.isDish,
      ),
    );
    if (result == null || !mounted) return;
    final journal = ref.read(journalServiceProvider);
    await _run(
      entry.isDish ? 'Plat modifié ici' : 'Quantité modifiée',
      () => journal.update(entry, result.items),
    );
  }

  void _remove(JournalEntry entry) {
    final journal = ref.read(journalServiceProvider);
    _run(
      entry.isDish ? 'Plat supprimé' : 'Aliment supprimé',
      () => journal.remove(entry),
    );
  }

  Future<void> _defineGoal() async {
    final message = await openGoalFlow(context);
    if (message == null || !mounted) return;
    showInfo(ScaffoldMessenger.of(context), message, besideButton: true);
  }

  Future<void> _run(String done, Future<JournalUndo> Function() action) =>
      runWithUndo(context, done, action, besideButton: true);

  @override
  Widget build(BuildContext context) {
    final journal = ref.watch(journalProvider);
    final target = ref.watch(targetProvider).value;
    final weight = ref.watch(weightProvider).value;
    final goal = ref.watch(goalProvider);
    final recipes = {
      for (final r in ref.watch(recipesProvider).value ?? const <Recipe>[])
        r.id: r,
    };
    return PopScope(
      canPop: !_open,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _open) _toggle();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeFocus(
            excluding: _open,
            child: ExcludeSemantics(
              excluding: _open,
              child: PageFrame(
                title: 'Aujourd’hui',
                children: journal.hasValue
                    ? _content(
                        journal.requireValue,
                        target,
                        weight,
                        recipes,
                        canDefineGoal:
                            target == null &&
                            goal.hasValue &&
                            goal.value == null,
                      )
                    : [
                        LoadState(
                          failed: journal.hasError,
                          onRetry: () => ref.invalidate(journalProvider),
                        ),
                      ],
              ),
            ),
          ),
          QuickAdd(open: _open, onToggle: _toggle, onChoice: _choose),
        ],
      ),
    );
  }

  List<Widget> _content(
    List<Meal> meals,
    DailyTargetSnapshot? target,
    double? weight,
    Map<String, Recipe> recipes, {
    required bool canDefineGoal,
  }) {
    final eaten = Nutrients([for (final m in meals) ...m.items]);
    final entries = {
      for (final type in mealsOfDay) type: JournalService.entries(meals, type),
    };
    final filled = entries.values.where((e) => e.isNotEmpty).length;
    return [
      CalorieCard(
        eaten: eaten,
        target: target,
        weightKg: weight,
        onDefineGoal: canDefineGoal ? _defineGoal : null,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 32, 2, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text('Mes repas', style: display(28)),
              ),
            ),
            Text(
              '$filled sur ${mealsOfDay.length}',
              style: body(14, weight: 600),
            ),
          ],
        ),
      ),
      for (final type in mealsOfDay)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: MealCard(
            type: type,
            entries: entries[type]!,
            hint: _hint(eaten, target?.target),
            isModified: (e) =>
                e.isDish &&
                JournalService.isModified(e.meal, recipes[e.meal.recipeId]),
            onAdd: () => _toggle(type),
            onEdit: _edit,
            onRemove: _remove,
          ),
        ),
    ];
  }

  String _hint(Nutrients eaten, Macros? goal) {
    if (goal == null) return 'Rien de noté.';
    final kcal = round10(goal.calories) - eaten.kcal;
    final protein = goal.protein - eaten.protein;
    if (kcal <= 0) return 'Rien de noté.';
    return 'Il te reste ${formatNumber(kcal)} kcal'
        '${protein > 0 ? ' et ${formatNumber(protein)} g de protéines' : ''}.';
  }
}
