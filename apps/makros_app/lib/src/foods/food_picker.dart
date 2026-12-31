import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_models/models.dart';

import '../data/providers.dart';
import '../text.dart';
import '../theme.dart';
import '../widgets/fields.dart';
import '../widgets/page_frame.dart';
import '../widgets/sheet.dart';
import 'food_editor.dart';

/// Coche un ou plusieurs aliments. [present] : déjà dans le plat.
Future<List<Food>?> openFoodPicker(
  BuildContext context, {
  required String subtitle,
  Set<String> present = const {},
}) => openSheet<List<Food>>(
  context,
  FoodPicker(subtitle: subtitle, present: present),
);

class FoodPicker extends ConsumerStatefulWidget {
  const FoodPicker({super.key, required this.subtitle, required this.present});

  final String subtitle;
  final Set<String> present;

  @override
  ConsumerState<FoodPicker> createState() => _FoodPickerState();
}

class _FoodPickerState extends ConsumerState<FoodPicker> {
  // Gardée d'une recherche et d'un onglet à l'autre.
  final _selected = <String, Food>{};
  var _query = '';
  var _tab = 0;

  Future<void> _create() async {
    final food = await openFoodEditor(context, name: _query.trim());
    if (food == null || !mounted) return;
    final repository = ref.read(foodRepositoryProvider);
    final userId = ref.read(userIdProvider);
    await runWithUndo(context, 'Aliment créé', () async {
      await repository.saveFood(food, userId: userId);
      if (mounted) setState(() => _selected[food.id] = food);
      return null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(foodCatalogProvider);
    final count = _selected.length;
    return SheetFrame(
      title: 'Ajouter des aliments',
      subtitle: widget.subtitle,
      tall: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PillTabs(
            labels: const ['Tous', 'Favoris'],
            selected: _tab,
            onSelected: (i) => setState(() => _tab = i),
          ),
          const SizedBox(height: 12),
          LabeledField(
            label: 'Rechercher un aliment',
            search: true,
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: catalog.hasValue
                ? _list(catalog.requireValue)
                : LoadState(
                    failed: catalog.hasError,
                    onRetry: () => ref.invalidate(foodCatalogProvider),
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
          onPressed: count == 0
              ? null
              : () => Navigator.pop(context, _selected.values.toList()),
          child: Text(count == 0 ? 'Ajouter' : 'Ajouter ($count)'),
        ),
      ],
    );
  }

  Widget _list(FoodCatalog catalog) {
    final source = _tab == 0 ? catalog.all : catalog.favoriteFoods;
    final foods = [
      for (final f in source)
        if (matchesSearch(f.name, _query)) f,
    ];
    return ListView.builder(
      itemCount: foods.length + 1,
      itemBuilder: (context, i) {
        if (i < foods.length) return _row(foods[i]);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (foods.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 12),
                child: Text(
                  source.isNotEmpty
                      ? 'Aucun résultat.'
                      : _tab == 0
                      ? 'Aucun aliment. Crée le premier.'
                      : 'Aucun favori.',
                ),
              ),
            OutlinedButton(
              onPressed: _create,
              child: const Text('Créer un aliment'),
            ),
          ],
        );
      },
    );
  }

  Widget _row(Food food) {
    final present = widget.present.contains(food.id);
    final checked = _selected.containsKey(food.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: present
            ? Colors.transparent
            : checked
            ? Palette.lilas
            : Palette.blanc,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: CheckboxListTile(
          contentPadding: const EdgeInsets.only(left: 14, right: 8),
          activeColor: Palette.encre,
          title: Text(food.name, style: body(15, weight: 700)),
          subtitle: Text(
            present
                ? 'Déjà dans le plat'
                : '${formatNumber(food.macros.calories)} kcal pour 100 '
                      '${unitLabel(food.nutritionBasis.unit)}',
            style: body(13),
          ),
          value: checked,
          enabled: !present,
          onChanged: (on) => setState(
            () => on! ? _selected[food.id] = food : _selected.remove(food.id),
          ),
        ),
      ),
    );
  }
}
