import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';

import '../data/app_storage.dart';
import '../data/providers.dart';
import '../foods/food_editor.dart';
import '../foods/items_editor.dart';
import '../recipes/recipes_screen.dart';
import '../text.dart';
import '../theme.dart';
import '../today/meal_card.dart';
import '../widgets/fields.dart';
import '../widgets/list_box.dart';
import '../widgets/page_frame.dart';
import '../widgets/sheet.dart';
import '../widgets/tone.dart';
import 'availability.dart';
import 'day_strip.dart';

/// Enregistre [plan], avec annulation.
Future<void> savePlan(
  BuildContext context,
  PlannedMealRepository repository,
  PlannedMeal plan,
) => runWithUndo(
  context,
  'Prévu ${plan.type.destination}, ${dayLabel(plan.date).toLowerCase()}',
  () async {
    await repository.savePlan(plan);
    return () => repository.deletePlan(plan.id);
  },
  aboveButton: true,
);

String _slot(DateTime day, MealType type) =>
    '${dayLabel(day)}, ${type.label.toLowerCase()}';

/// Choisit un plat ou un aliment pour un repas. Rend un [PlannedMeal] à
/// enregistrer.
class PlanPicker extends ConsumerStatefulWidget {
  const PlanPicker({super.key, required this.day, required this.type});

  final DateTime day;
  final MealType type;

  @override
  ConsumerState<PlanPicker> createState() => _PlanPickerState();
}

class _PlanPickerState extends ConsumerState<PlanPicker> {
  var _tab = 0;
  var _query = '';

  Future<void> _pickRecipe(Recipe recipe) async {
    final plan = await openSheet<PlannedMeal>(
      context,
      PortionsSheet(recipe: recipe, day: widget.day, type: widget.type),
    );
    if (plan != null && mounted) Navigator.pop(context, plan);
  }

  Future<void> _pickFood(Food food) async {
    final result = await openSheet<ItemsResult>(
      context,
      ItemsEditor(
        title: food.name,
        subtitle: _slot(widget.day, widget.type),
        items: [newItem(food)],
        canChangeList: false,
        saveLabel: 'Prévoir',
      ),
    );
    if (result == null || !mounted) return;
    final now = DateTime.now().toUtc();
    Navigator.pop(
      context,
      PlannedMeal(
        id: newUuid(),
        userId: ref.read(userIdProvider),
        date: widget.day,
        type: widget.type,
        items: result.items,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<void> _createFood() async {
    final food = await openFoodEditor(context, name: _query.trim());
    if (food == null || !mounted) return;
    final repository = ref.read(foodRepositoryProvider);
    final userId = ref.read(userIdProvider);
    await runWithUndo(context, 'Aliment créé', () async {
      await repository.saveFood(food, userId: userId);
      return null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final recipes = ref.watch(recipesProvider);
    final catalog = ref.watch(foodCatalogProvider);
    final pantry = ref.watch(pantryProvider).value ?? const <PantryItem>[];
    final dishes = _tab == 0;
    final source = dishes ? recipes : catalog;
    return SheetFrame(
      title: dishes ? 'Prévoir un plat' : 'Prévoir un aliment',
      subtitle: _slot(widget.day, widget.type),
      tall: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PillTabs(
            labels: const ['Plats', 'Aliments'],
            selected: _tab,
            onSelected: (i) => setState(() => _tab = i),
          ),
          const SizedBox(height: 12),
          LabeledField(
            label: 'Rechercher',
            search: true,
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: !source.hasValue
                ? LoadState(
                    failed: source.hasError,
                    onRetry: () => dishes
                        ? ref.invalidate(recipesProvider)
                        : ref.invalidate(foodCatalogProvider),
                  )
                : _list(
                    dishes
                        ? [
                            for (final r in recipes.requireValue)
                              if (r.ingredients.isNotEmpty &&
                                  matchesSearch(r.name, _query))
                                LightRow(
                                  title: r.name,
                                  detail: availabilityText(
                                    missingFor(r, pantry),
                                  ),
                                  value: _kcal(r, 1),
                                  onTap: () => _pickRecipe(r),
                                ),
                          ]
                        : [
                            for (final f in catalog.requireValue.all)
                              if (matchesSearch(f.name, _query))
                                LightRow(
                                  title: f.name,
                                  detail:
                                      '${formatNumber(f.macros.calories)} '
                                      'kcal pour 100 '
                                      '${unitLabel(f.nutritionBasis.unit)}',
                                  onTap: () => _pickFood(f),
                                ),
                          ],
                  ),
          ),
        ],
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Retour'),
        ),
        FilledButton(
          onPressed: dishes ? () => createRecipe(context, ref) : _createFood,
          child: Text(dishes ? 'Créer un plat' : 'Créer un aliment'),
        ),
      ],
    );
  }

  Widget _list(List<Widget> rows) => rows.isEmpty
      ? Padding(
          padding: const EdgeInsets.all(6),
          child: Text(
            _query.trim().isNotEmpty
                ? 'Aucun résultat.'
                : _tab == 0
                ? 'Aucun plat. Crée le premier.'
                : 'Aucun aliment. Crée le premier.',
          ),
        )
      : ListView(children: rows);
}

String? _kcal(Recipe recipe, double servings) {
  final macros = recipe.macrosPerServing;
  return macros == null
      ? null
      : '${formatNumber(macros.calories * servings)} kcal';
}

String portionsLabel(double servings) =>
    '${formatNumber(servings)} portion${servings >= 2 ? 's' : ''}';

/// Nombre de portions d'un plat prévu, par demi-portion.
class PortionsSheet extends ConsumerStatefulWidget {
  const PortionsSheet({
    super.key,
    required this.recipe,
    required this.day,
    required this.type,
  });

  final Recipe recipe;
  final DateTime day;
  final MealType type;

  @override
  ConsumerState<PortionsSheet> createState() => _PortionsSheetState();
}

class _PortionsSheetState extends ConsumerState<PortionsSheet> {
  var _servings = 1.0;

  void _step(double by) =>
      setState(() => _servings = (_servings + by).clamp(.5, 20));

  void _save() {
    final now = DateTime.now().toUtc();
    Navigator.pop(
      context,
      PlannedMeal(
        id: newUuid(),
        userId: ref.read(userIdProvider),
        date: widget.day,
        type: widget.type,
        // Gardé si le plat est supprimé plus tard.
        name: widget.recipe.name,
        recipeId: widget.recipe.id,
        recipeServings: _servings,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pantry = ref.watch(pantryProvider).value ?? const <PantryItem>[];
    final missing = missingFor(widget.recipe, pantry);
    final kcal = _kcal(widget.recipe, _servings);
    return SheetFrame(
      title: widget.recipe.name,
      subtitle: _slot(widget.day, widget.type),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: Palette.blanc,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('Portions', style: body(15, weight: 700)),
                    ),
                    IconButton(
                      tooltip: 'Moins de portions',
                      onPressed: _servings > .5 ? () => _step(-.5) : null,
                      icon: const Icon(Icons.remove_rounded),
                    ),
                    Semantics(
                      liveRegion: true,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 40),
                        child: Text(
                          formatNumber(_servings),
                          textAlign: TextAlign.center,
                          style: body(20, weight: 700),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Plus de portions',
                      onPressed: () => _step(.5),
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (kcal != null) Text(kcal, style: display(26)),
                  const SizedBox(height: 4),
                  Text(
                    missing.isEmpty
                        ? 'Tu as tout pour une portion.'
                        : '${availabilityText(missing)}. Ce qui manque ira '
                              'dans ta liste de courses.',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Retour'),
        ),
        FilledButton(onPressed: _save, child: const Text('Prévoir')),
      ],
    );
  }
}

/// Jour et repas d'un plat choisi depuis le garde-manger. Rend un
/// [PlannedMeal] à enregistrer.
class WhenSheet extends ConsumerStatefulWidget {
  const WhenSheet({super.key, required this.recipe});

  final Recipe recipe;

  @override
  ConsumerState<WhenSheet> createState() => _WhenSheetState();
}

class _WhenSheetState extends ConsumerState<WhenSheet> {
  late final _first = ref.read(todayProvider);
  late var _day = _first;

  Future<void> _pick(MealType type) async {
    final plan = await openSheet<PlannedMeal>(
      context,
      PortionsSheet(recipe: widget.recipe, day: _day, type: type),
    );
    if (plan != null && mounted) Navigator.pop(context, plan);
  }

  @override
  Widget build(BuildContext context) {
    final plans = ref.watch(plansProvider(_first)).value ?? const [];
    return SheetFrame(
      title: 'Quand le manger ?',
      subtitle: widget.recipe.name,
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DayStrip(
              first: _first,
              plans: plans,
              isSelected: (d) => d == _day,
              onSelected: (d) => setState(() => _day = d),
            ),
            const SizedBox(height: 14),
            for (final type in mealsOfDay)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ToneCard(
                  tone: toneOf(type),
                  radius: 22,
                  bubbles: false,
                  child: Semantics(
                    button: true,
                    child: InkWell(
                      onTap: () => _pick(type),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 60),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        alignment: Alignment.center,
                        child: SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            children: [
                              Text(type.label, style: display(20)),
                              Text(
                                plans.any(
                                      (p) => p.date == _day && p.type == type,
                                    )
                                    ? 'Déjà prévu'
                                    : 'Rien de prévu',
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Retour'),
        ),
      ],
    );
  }
}
