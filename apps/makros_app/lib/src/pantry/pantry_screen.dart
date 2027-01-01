import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_models/models.dart';

import '../data/providers.dart';
import '../foods/food_picker.dart';
import '../planning/availability.dart';
import '../planning/plan_sheets.dart';
import '../planning/week_screen.dart';
import '../text.dart';
import '../widgets/fields.dart';
import '../widgets/list_box.dart';
import '../widgets/page_frame.dart';
import '../widgets/sheet.dart';
import '../widgets/tone.dart';
import 'quantities_sheet.dart';

/// Ce que l'utilisateur a chez lui, et les plats faisables avec.
class PantryScreen extends ConsumerStatefulWidget {
  const PantryScreen({super.key, required this.onPlanned});

  /// Ouvre la semaine, une fois le plat prévu.
  final VoidCallback onPlanned;

  @override
  ConsumerState<PantryScreen> createState() => _PantryScreenState();
}

class _PantryScreenState extends ConsumerState<PantryScreen> {
  var _query = '';

  Future<void> _plan(Recipe recipe) async {
    final repository = ref.read(plannedMealRepositoryProvider);
    final plan = await openSheet<PlannedMeal>(
      context,
      WhenSheet(recipe: recipe),
    );
    if (plan == null || !mounted) return;
    ref.read(plannedDayProvider.notifier).show(plan.date);
    widget.onPlanned();
    await savePlan(context, repository, plan);
  }

  Future<void> _add(List<PantryItem> pantry) async {
    var quantities = const <double?>[];
    final selection = await openSheet<FoodSelection>(
      context,
      FoodPicker(
        title: 'Ajouter au garde-manger',
        subtitle: 'Coche ce que tu as chez toi.',
        present: {for (final p in pantry) p.foodId},
        presentLabel: 'Déjà chez toi',
        onContinue: (selection) async {
          final result = await openSheet<List<double?>>(
            context,
            QuantitiesSheet(
              subtitle:
                  'Laisse vide si tu ne sais pas : l’aliment sera « en '
                  'stock ».',
              hint: 'En stock',
              lines: [
                for (final f in selection.foods)
                  (name: f.name, unit: unitLabel(f.nutritionBasis.unit)),
              ],
            ),
          );
          if (result == null) return false;
          quantities = result;
          return true;
        },
      ),
    );
    if (selection == null || !mounted) return;
    final repository = ref.read(pantryRepositoryProvider);
    final userId = ref.read(userIdProvider);
    final foods = selection.foods;
    await runWithUndo(
      context,
      foods.length > 1 ? '${foods.length} aliments ajoutés' : 'Aliment ajouté',
      () async {
        final now = DateTime.now().toUtc();
        for (final (i, food) in foods.indexed) {
          await repository.setItem(
            PantryItem.fromFood(
              userId: userId,
              food: food,
              availableQuantity: quantities[i],
              now: now,
            ),
          );
        }
        return () async {
          for (final f in foods) {
            await repository.removeItem(userId, f.id);
          }
        };
      },
      aboveButton: true,
    );
  }

  Future<void> _edit(PantryItem item) async {
    final change = await openSheet<_StockChange>(context, _StockSheet(item));
    if (change == null || !mounted) return;
    final repository = ref.read(pantryRepositoryProvider);
    await runWithUndo(
      context,
      change.remove ? '${item.foodName} retiré' : 'Quantité modifiée',
      () async {
        if (change.remove) {
          await repository.removeItem(item.userId, item.foodId);
        } else {
          await repository.setItem(
            PantryItem(
              userId: item.userId,
              foodId: item.foodId,
              foodName: item.foodName,
              nutritionBasis: item.nutritionBasis,
              macrosPer100: item.macrosPer100,
              servingSize: item.servingSize,
              unit: item.unit,
              availableQuantity: change.quantity,
              createdAt: item.createdAt,
              updatedAt: DateTime.now().toUtc(),
            ),
          );
        }
        return () => repository.setItem(item);
      },
      aboveButton: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pantry = ref.watch(pantryProvider);
    final recipes = ref.watch(recipesProvider).value ?? const <Recipe>[];
    return PageFrame(
      title: 'Garde-manger',
      action: FilledButton(
        onPressed: pantry.hasValue ? () => _add(pantry.requireValue) : null,
        child: const Text('Ajouter des aliments'),
      ),
      children: pantry.hasValue
          ? _content(pantry.requireValue, recipes)
          : [
              LoadState(
                failed: pantry.hasError,
                onRetry: () => ref.invalidate(pantryProvider),
              ),
            ],
    );
  }

  List<Widget> _content(List<PantryItem> pantry, List<Recipe> recipes) {
    final cookable = cookableRecipes(recipes, pantry);
    final shown = [
      for (final p in pantry)
        if (matchesSearch(p.foodName, _query)) p,
    ];
    return [
      ListBox(
        tone: CardTone.lilas,
        title: 'Plats faisables',
        count: cookable.length,
        children: [
          if (cookable.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 0, 8, 14),
              child: Text('Aucun plat avec ce que tu as, pour l’instant.'),
            ),
          for (final c in cookable)
            LightRow(
              title: c.recipe.name,
              detail: availabilityText(c.missing),
              value: 'Prévoir',
              onTap: () => _plan(c.recipe),
            ),
        ],
      ),
      LabeledField(
        label: 'Rechercher un aliment',
        search: true,
        onChanged: (v) => setState(() => _query = v),
      ),
      const SizedBox(height: 14),
      ListBox(
        tone: CardTone.sauge,
        title: 'Chez toi',
        count: shown.length,
        children: [
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 14),
              child: Text(
                pantry.isEmpty
                    ? 'Rien pour l’instant. Ajoute ce que tu as chez toi.'
                    : 'Aucun résultat.',
              ),
            ),
          for (final p in shown)
            LightRow(
              title: p.foodName,
              value: switch (p.availableQuantity) {
                null => 'En stock',
                final q => '${formatNumber(q)} ${unitLabel(p.unit)}',
              },
              onTap: () => _edit(p),
            ),
        ],
      ),
    ];
  }
}

typedef _StockChange = ({double? quantity, bool remove});

class _StockSheet extends StatefulWidget {
  const _StockSheet(this.item);

  final PantryItem item;

  @override
  State<_StockSheet> createState() => _StockSheetState();
}

class _StockSheetState extends State<_StockSheet> {
  late final _field = TextEditingController(
    text: switch (widget.item.availableQuantity) {
      null => '',
      final q => formatInput(q),
    },
  );

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: widget.item.foodName,
    subtitle: 'Laisse vide si tu ne sais pas : « en stock » suffit.',
    content: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          QuantityField(
            label: 'Quantité',
            semanticsLabel: 'Quantité de ${widget.item.foodName}',
            unit: unitLabel(widget.item.unit),
            controller: _field,
            hint: 'En stock',
          ),
          const SizedBox(height: 2),
          OutlinedButton(
            onPressed: () => Navigator.pop<_StockChange>(context, (
              quantity: null,
              remove: true,
            )),
            child: const Text('Retirer du garde-manger'),
          ),
        ],
      ),
    ),
    actions: [
      OutlinedButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annuler'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop<_StockChange>(context, (
          quantity: parseNumber(_field.text),
          remove: false,
        )),
        child: const Text('Enregistrer'),
      ),
    ],
  );
}
