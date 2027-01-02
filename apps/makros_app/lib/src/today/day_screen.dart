import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart' show mealFromPlan;

import '../data/app_storage.dart';
import '../data/providers.dart';
import '../foods/add_food.dart';
import '../foods/food_picker.dart';
import '../foods/items_editor.dart';
import '../goals/goal_flow.dart';
import '../nutrients.dart';
import '../planning/plan_sheets.dart';
import '../planning/week_screen.dart';
import '../recipes/recipe_picker.dart';
import '../text.dart';
import '../theme.dart';
import '../widgets/page_frame.dart';
import '../widgets/sheet.dart';
import 'calorie_card.dart';
import 'day_entry.dart';
import 'dish_sheet.dart';
import 'meal_card.dart';
import 'meal_fields.dart';
import 'quick_add.dart';

/// « Mes repas » : un jour par page, à glisser. Ce qui est mangé et ce qui
/// est prévu sont au même endroit.
class DayScreen extends ConsumerStatefulWidget {
  const DayScreen({super.key, required this.onShopping});

  /// Ouvre les courses, une fois la liste créée.
  final VoidCallback onShopping;

  @override
  ConsumerState<DayScreen> createState() => _DayScreenState();
}

/// Origine des numéros de page.
final _firstDay = DateTime.utc(2000);

int _pageOf(DateTime day) => day.difference(_firstDay).inDays;
DateTime _dayOf(int page) => _firstDay.add(Duration(days: page));

class _DayScreenState extends ConsumerState<DayScreen> {
  late final _pages = PageController(
    initialPage: _pageOf(ref.read(shownDayProvider)),
  );
  var _open = false;

  /// Repas d'où vient la demande ; sinon, choisi selon l'heure.
  MealType? _type;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _show(DateTime day) => ref.read(pickedDayProvider.notifier).show(day);

  /// Le jour a changé autrement que par un glissement.
  void _follow(DateTime day) {
    final page = _pageOf(day);
    final distance = (page - _pages.page!).abs();
    if (_pages.page!.round() == page) return;
    if (distance > 1.5 || MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(page);
    } else {
      _pages.animateToPage(
        page,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  void _toggle([MealType? type]) => setState(() {
    _open = !_open;
    _type = _open ? type : null;
  });

  Future<void> _openWeek() async {
    final day = await Navigator.push<DateTime>(
      context,
      MaterialPageRoute(
        builder: (_) => WeekScreen(
          day: ref.read(shownDayProvider),
          onShopping: widget.onShopping,
        ),
      ),
    );
    if (day != null && mounted) _show(day);
  }

  Future<void> _choose(QuickChoice choice) async {
    final day = ref.read(shownDayProvider);
    final today = ref.read(todayProvider);
    final destination = (
      type: _type ?? mealAt(DateTime.now()),
      // Un jour à venir ne peut être que prévu.
      eaten: !day.isAfter(today),
    );
    _toggle();
    switch (choice) {
      case QuickChoice.scan:
        final food = await scanFood(context, ref);
        if (food == null || !mounted) return;
        final result = await _askQuantities([food], day, destination);
        if (result != null && mounted) await _addFoods(result, day);
      case QuickChoice.food:
        ItemsResult? result;
        await openFoodPicker(
          context,
          title: 'Ajouter un aliment',
          subtitle: _forDay(day),
          onContinue: (selection) async {
            result = await _askQuantities(selection.foods, day, destination);
            return result != null;
          },
        );
        if (result != null && mounted) await _addFoods(result!, day);
      case QuickChoice.dish:
        (Recipe, DishResult)? picked;
        await openSheet<void>(
          context,
          RecipePicker(
            subtitle: _forDay(day),
            onPick: (recipe) async {
              final result = await openSheet<DishResult>(
                context,
                DishSheet(
                  recipe: recipe,
                  subtitle: _forDay(day),
                  destination: destination,
                  asksEaten: day == today,
                ),
              );
              if (result != null) picked = (recipe, result);
              return result != null;
            },
          ),
        );
        if (picked case (final recipe, final result)? when mounted) {
          await _addDish(recipe, result, day);
        }
    }
  }

  /// « Pour demain », « Pour lundi 4 janvier ».
  String _forDay(DateTime day) {
    final today = ref.read(todayProvider);
    final near = day.difference(today).inDays.abs() <= 1;
    return 'Pour '
        '${(near ? dayTitle(day, today) : fullDayLabel(day)).toLowerCase()}';
  }

  Future<ItemsResult?> _askQuantities(
    List<Food> foods,
    DateTime day,
    Destination destination,
  ) async {
    final recents = await ref
        .read(recentFoodsProvider.future)
        .catchError((_) => const <Never>[]);
    if (!mounted) return null;
    final last = {for (final r in recents) r.lastItem.foodId: r.lastItem};
    return openSheet<ItemsResult>(
      context,
      ItemsEditor(
        title: 'Quantités et repas',
        subtitle: _forDay(day),
        items: [for (final f in foods) newItem(f, last: last[f.id])],
        destination: destination,
        asksEaten: day == ref.read(todayProvider),
      ),
    );
  }

  Future<void> _addFoods(ItemsResult result, DateTime day) async {
    final (:type, :eaten) = result.destination!;
    final items = result.items;
    final userId = ref.read(userIdProvider);
    final journal = ref.read(journalServiceProvider);
    final plans = ref.read(plannedMealRepositoryProvider);
    final count = items.length;
    final verb = eaten ? 'ajouté' : 'prévu';
    await _run('${count > 1 ? '$count aliments ${verb}s' : 'Aliment $verb'} '
        '${type.destination}', () async {
      if (eaten) {
        return journal.addFoods(userId, items, date: day, type: type);
      }
      final now = DateTime.now().toUtc();
      // Un repas prévu par aliment : chacun se marque seul comme mangé.
      final added = [
        for (final i in items)
          PlannedMeal(
            id: newUuid(),
            userId: userId,
            date: day,
            type: type,
            items: [i],
            createdAt: now,
            updatedAt: now,
          ),
      ];
      for (final p in added) {
        await plans.savePlan(p);
      }
      return () async {
        for (final p in added) {
          await plans.deletePlan(p.id);
        }
      };
    });
  }

  Future<void> _addDish(Recipe recipe, DishResult result, DateTime day) async {
    final (:type, :eaten) = result.destination;
    final journal = ref.read(journalServiceProvider);
    final plans = ref.read(plannedMealRepositoryProvider);
    await _run(
      'Plat ${eaten ? 'ajouté' : 'prévu'} ${type.destination}',
      () async {
        if (eaten) {
          return journal.addRecipe(
            recipe,
            date: day,
            type: type,
            servings: result.servings,
          );
        }
        final plan = planDish(
          recipe,
          servings: result.servings,
          day: day,
          type: type,
        );
        await plans.savePlan(plan);
        return () => plans.deletePlan(plan.id);
      },
    );
  }

  void _eat(DayEntry entry) {
    final plan = entry.plan!;
    final plans = ref.read(plannedMealRepositoryProvider);
    _run('Compté comme mangé', () async {
      await plans.markEaten(
        plan.id,
        mealFromPlan(
          plan,
          recipe: entry.recipe,
          mealId: newUuid(),
          newItemId: newUuid,
          now: DateTime.now().toUtc(),
        ),
      );
      return () => plans.unmarkEaten(plan.id);
    });
  }

  Future<void> _edit(DayEntry entry) async {
    final result = await openSheet<ItemsResult>(
      context,
      ItemsEditor(
        title: entry.name,
        subtitle: entry.isDish
            ? 'Pour ce jour seulement. Ton plat enregistré reste identique.'
            : 'Change la quantité.',
        items: entry.items,
        canChangeList: entry.isDish,
      ),
    );
    if (result == null || !mounted) return;
    final done = entry.isDish ? 'Plat modifié ici' : 'Quantité modifiée';
    if (entry.journal case final line?) {
      final journal = ref.read(journalServiceProvider);
      return _run(done, () => journal.update(line, result.items));
    }
    final plan = entry.plan!;
    final plans = ref.read(plannedMealRepositoryProvider);
    await _run(done, () async {
      await plans.savePlan(
        PlannedMeal(
          id: plan.id,
          userId: plan.userId,
          date: plan.date,
          type: plan.type,
          // Le plat prévu se détache du plat enregistré.
          name: entry.isDish ? entry.name : plan.name,
          items: [
            for (final i in result.items)
              entry.isDish
                  ? JournalService.withQuantity(i, i.quantity, id: newUuid())
                  : i,
          ],
          createdAt: plan.createdAt,
          updatedAt: plan.updatedAt,
        ),
      );
      return () => plans.savePlan(plan);
    });
  }

  void _remove(DayEntry entry) {
    final done = entry.isDish ? 'Plat supprimé' : 'Aliment supprimé';
    if (entry.journal case final line?) {
      final journal = ref.read(journalServiceProvider);
      _run(done, () => journal.remove(line));
      return;
    }
    final plan = entry.plan!;
    final plans = ref.read(plannedMealRepositoryProvider);
    _run(done, () async {
      await plans.deletePlan(plan.id);
      return () => plans.savePlan(plan);
    });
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
    ref.listen(shownDayProvider, (_, day) => _follow(day));
    // Les jours voisins sont lus d'avance : rien à attendre en glissant.
    final shown = ref.watch(shownDayProvider);
    for (final step in const [-1, 1]) {
      final day = shown.add(Duration(days: step));
      ref
        ..watch(loggedMealsProvider((from: day, to: day)))
        ..watch(targetProvider(day));
    }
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
              child: PageView.builder(
                controller: _pages,
                onPageChanged: (page) => _show(_dayOf(page)),
                itemBuilder: (context, page) => _DayPage(
                  day: _dayOf(page),
                  onDay: _show,
                  onWeek: _openWeek,
                  onDefineGoal: _defineGoal,
                  onAdd: _toggle,
                  onEat: _eat,
                  onEdit: _edit,
                  onRemove: _remove,
                ),
              ),
            ),
          ),
          QuickAdd(open: _open, onToggle: _toggle, onChoice: _choose),
        ],
      ),
    );
  }
}

class _DayPage extends ConsumerWidget {
  const _DayPage({
    required this.day,
    required this.onDay,
    required this.onWeek,
    required this.onDefineGoal,
    required this.onAdd,
    required this.onEat,
    required this.onEdit,
    required this.onRemove,
  });

  final DateTime day;
  final ValueChanged<DateTime> onDay;
  final VoidCallback onWeek;
  final VoidCallback onDefineGoal;
  final void Function(MealType) onAdd;
  final void Function(DayEntry) onEat;
  final void Function(DayEntry) onEdit;
  final void Function(DayEntry) onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = (from: day, to: day);
    final today = ref.watch(todayProvider);
    final logged = ref.watch(loggedMealsProvider(period));
    final recipes = ref.watch(recipesProvider);
    return PageFrame(
      title: dayTitle(day, today),
      trailing: IconButton(
        tooltip: 'Voir la semaine',
        onPressed: onWeek,
        icon: const Icon(Icons.calendar_month_outlined),
      ),
      children: [
        _nav(today),
        const SizedBox(height: 8),
        if (logged.hasValue && recipes.hasValue)
          ..._content(ref, today, logged.requireValue, {
            for (final r in recipes.requireValue) r.id: r,
          })
        else
          LoadState(
            failed: logged.hasError || recipes.hasError,
            onRetry: () => ref
              ..invalidate(loggedMealsProvider(period))
              ..invalidate(recipesProvider),
          ),
      ],
    );
  }

  Widget _nav(DateTime today) => Row(
    children: [
      IconButton(
        tooltip: 'Jour précédent',
        onPressed: () => onDay(day.subtract(const Duration(days: 1))),
        icon: const Icon(Icons.chevron_left_rounded),
      ),
      Expanded(
        child: Column(
          children: [
            Text(
              fullDayLabel(day),
              textAlign: TextAlign.center,
              style: body(15, weight: 700),
            ),
            if (day != today)
              TextButton(
                onPressed: () => onDay(today),
                child: Text(
                  'Revenir à aujourd’hui',
                  textAlign: TextAlign.center,
                  style: body(
                    14,
                    weight: 600,
                  ).copyWith(decoration: TextDecoration.underline),
                ),
              ),
          ],
        ),
      ),
      IconButton(
        tooltip: 'Jour suivant',
        onPressed: () => onDay(day.add(const Duration(days: 1))),
        icon: const Icon(Icons.chevron_right_rounded),
      ),
    ],
  );

  List<Widget> _content(
    WidgetRef ref,
    DateTime today,
    LoggedMeals logged,
    Map<String, Recipe> recipes,
  ) {
    final target = ref.watch(targetProvider(day)).value;
    final goal = ref.watch(goalProvider);
    final isFuture = day.isAfter(today);
    final entries = {
      for (final type in mealsOfDay) type: entriesOf(logged, recipes, type),
    };
    final all = entries.values.expand((e) => e);
    final counted = all.where((e) => isFuture || !e.isPlanned);
    return [
      CalorieCard(
        eaten: Nutrients(counted.expand((e) => e.items)),
        planned: isFuture,
        stillPlannedKcal: day == today
            ? kcalOf(all.where((e) => e.isPlanned))
            : 0,
        target: target,
        weightKg: ref.watch(weightProvider).value,
        onDefineGoal: target == null && goal.hasValue && goal.value == null
            ? onDefineGoal
            : null,
      ),
      const SizedBox(height: 18),
      for (final type in mealsOfDay)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: MealCard(
            type: type,
            entries: entries[type]!,
            isFuture: isFuture,
            onAdd: () => onAdd(type),
            onEat: onEat,
            onEdit: onEdit,
            onRemove: onRemove,
          ),
        ),
    ];
  }
}
