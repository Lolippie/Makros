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

/// Aliments cochés, et noms écrits à la main s'ils sont permis.
typedef FoodSelection = ({List<Food> foods, List<String> names});

/// Coche un ou plusieurs aliments. [present] : déjà dans le plat.
Future<List<Food>?> openFoodPicker(
  BuildContext context, {
  required String subtitle,
  Set<String> present = const {},
}) async {
  final selection = await openSheet<FoodSelection>(
    context,
    FoodPicker(subtitle: subtitle, present: present),
  );
  return selection?.foods;
}

class FoodPicker extends ConsumerStatefulWidget {
  const FoodPicker({
    super.key,
    this.title = 'Ajouter des aliments',
    required this.subtitle,
    required this.present,
    this.presentLabel = 'Déjà dans le plat',
    this.allowNames = false,
    this.onContinue,
  });

  final String title;
  final String subtitle;
  final Set<String> present;
  final String presentLabel;

  /// Accepte un nom absent des aliments (sel, essuie-tout).
  final bool allowNames;

  /// Étape suivante, ouverte par-dessus : faux pour revenir à la liste sans
  /// perdre la sélection.
  final Future<bool> Function(FoodSelection)? onContinue;

  @override
  ConsumerState<FoodPicker> createState() => _FoodPickerState();
}

class _FoodPickerState extends ConsumerState<FoodPicker> {
  // Gardée d'une recherche et d'un onglet à l'autre.
  final _selected = <String, Food>{};
  final _names = <String>[];
  final _search = TextEditingController();
  var _query = '';
  var _tab = 0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _done() async {
    final selection = (foods: _selected.values.toList(), names: [..._names]);
    final next = widget.onContinue;
    if (next != null && !await next(selection)) return;
    if (mounted) Navigator.pop(context, selection);
  }

  void _addName(String name) => setState(() {
    _names.add(name);
    _search.clear();
    _query = '';
  });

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
    final count = _selected.length + _names.length;
    final verb = widget.onContinue == null ? 'Ajouter' : 'Continuer';
    return SheetFrame(
      title: widget.title,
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
            label: widget.allowNames
                ? 'Rechercher, ou écrire un autre nom'
                : 'Rechercher un aliment',
            controller: _search,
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
          onPressed: count == 0 ? null : _done,
          child: Text(count == 0 ? verb : '$verb ($count)'),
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
    final name = _query.trim();
    final known = {
      for (final f in catalog.all) searchKey(f.name),
      for (final n in _names) searchKey(n),
    };
    final top = [
      for (final n in _names) _nameRow(n),
      if (widget.allowNames &&
          name.isNotEmpty &&
          !known.contains(searchKey(name)))
        _newName(name),
    ];
    return ListView.builder(
      itemCount: top.length + foods.length + 1,
      itemBuilder: (context, index) {
        if (index < top.length) return top[index];
        final i = index - top.length;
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

  Widget _nameRow(String name) => _tile(
    color: Palette.lilas,
    child: CheckboxListTile(
      contentPadding: const EdgeInsets.only(left: 14, right: 8),
      activeColor: Palette.encre,
      title: Text(name, style: body(15, weight: 700)),
      subtitle: Text('Hors de tes aliments', style: body(13)),
      value: true,
      onChanged: (_) => setState(() => _names.remove(name)),
    ),
  );

  Widget _newName(String name) => _tile(
    color: Palette.lilas,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      title: Text('Ajouter « $name »', style: body(15, weight: 700)),
      subtitle: Text(
        'Un nom libre, sans valeurs nutritionnelles',
        style: body(13),
      ),
      onTap: () => _addName(name),
    ),
  );

  Widget _tile({required Color color, required Widget child}) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Material(
      color: color,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: child,
    ),
  );

  Widget _row(Food food) {
    final present = widget.present.contains(food.id);
    final checked = _selected.containsKey(food.id);
    return _tile(
      color: present
          ? Colors.transparent
          : checked
          ? Palette.lilas
          : Palette.blanc,
      child: CheckboxListTile(
        contentPadding: const EdgeInsets.only(left: 14, right: 8),
        activeColor: Palette.encre,
        title: Text(food.name, style: body(15, weight: 700)),
        subtitle: Text(
          present
              ? widget.presentLabel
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
    );
  }
}
