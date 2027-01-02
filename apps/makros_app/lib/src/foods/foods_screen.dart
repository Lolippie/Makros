import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:makros_models/models.dart';

import '../data/providers.dart';
import '../text.dart';
import '../theme.dart';
import '../widgets/fields.dart';
import '../widgets/page_frame.dart';
import '../widgets/sheet.dart';
import '../widgets/slide_row.dart';
import '../widgets/tone.dart';
import 'add_food.dart';
import 'food_editor.dart';

class FoodsScreen extends ConsumerStatefulWidget {
  const FoodsScreen({super.key});

  @override
  ConsumerState<FoodsScreen> createState() => _FoodsScreenState();
}

class _FoodsScreenState extends ConsumerState<FoodsScreen> {
  var _query = '';
  var _tab = 0;

  void _toggleFavorite(Food food, FavoriteFood? favorite) {
    final repository = ref.read(favoriteRepositoryProvider);
    final userId = ref.read(userIdProvider);
    if (favorite != null) {
      runWithUndo(context, 'Retiré des favoris', () async {
        await repository.removeFood(userId, food.id);
        return () => repository.addFood(favorite);
      }, aboveButton: true);
    } else {
      runWithUndo(context, 'Ajouté aux favoris', () async {
        await repository.addFood(
          FavoriteFood.fromFood(
            userId: userId,
            food: food,
            now: DateTime.now().toUtc(),
          ),
        );
        return () => repository.removeFood(userId, food.id);
      }, aboveButton: true);
    }
  }

  Future<void> _edit(Food food) async {
    final edited = await openSheet<Food>(
      context,
      FoodEditor(
        id: food.id,
        draft: FoodDraft.fromFood(food),
        title: 'Modifier l’aliment',
        subtitle:
            'Tes plats et tes repas prévus suivent. Tes repas déjà mangés '
            'gardent leurs anciennes valeurs.',
      ),
    );
    if (edited == null || !mounted) return;
    final service = ref.read(foodEditServiceProvider);
    final userId = ref.read(userIdProvider);
    final today = ref.read(todayProvider);
    await runWithUndo(
      context,
      'Aliment modifié',
      () => service.update(userId, previous: food, food: edited, today: today),
      aboveButton: true,
    );
  }

  void _delete(Food food, FavoriteFood? favorite) {
    final foods = ref.read(foodRepositoryProvider);
    final favorites = ref.read(favoriteRepositoryProvider);
    final userId = ref.read(userIdProvider);
    runWithUndo(context, 'Aliment supprimé', () async {
      await foods.deleteFood(food.id);
      await favorites.removeFood(userId, food.id);
      return () async {
        await foods.restoreFood(food.id);
        if (favorite != null) await favorites.addFood(favorite);
      };
    }, aboveButton: true);
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(foodCatalogProvider);
    return PageFrame(
      title: 'Aliments',
      action: FilledButton(
        onPressed: () => addFood(context, ref, aboveButton: true),
        child: const Text('Ajouter un aliment'),
      ),
      children: [
        PillTabs(
          labels: const ['Aliments', 'Favoris'],
          selected: _tab,
          onSelected: (i) => setState(() => _tab = i),
        ),
        const SizedBox(height: 12),
        LabeledField(
          label: 'Rechercher un aliment',
          search: true,
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: 14),
        if (catalog.hasValue)
          _list(catalog.requireValue)
        else
          LoadState(
            failed: catalog.hasError,
            onRetry: () => ref.invalidate(foodCatalogProvider),
          ),
      ],
    );
  }

  Widget _list(FoodCatalog catalog) {
    final favoritesOnly = _tab == 1;
    final source = favoritesOnly ? catalog.favoriteFoods : catalog.all;
    final foods = [
      for (final f in source)
        if (matchesSearch(f.name, _query)) f,
    ];
    return ToneCard(
      tone: favoritesOnly ? CardTone.lilas : CardTone.sauge,
      padding: const EdgeInsets.fromLTRB(10, 20, 10, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    favoritesOnly ? 'Favoris' : 'Tes aliments',
                    style: display(22),
                  ),
                ),
                Text('${foods.length}', style: display(22)),
              ],
            ),
          ),
          if (foods.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 14),
              child: Text(
                source.isNotEmpty
                    ? 'Aucun résultat.'
                    : favoritesOnly
                    ? 'Aucun favori. Touche l’étoile d’un aliment pour le '
                          'retrouver ici.'
                    : 'Aucun aliment. Scanne un produit ou cherche-le par '
                          'son nom.',
              ),
            ),
          SlidableAutoCloseBehavior(
            child: Column(
              children: [
                for (final food in foods)
                  _row(food, catalog.favorites[food.id], favoritesOnly),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(Food food, FavoriteFood? favorite, bool favoritesOnly) => Padding(
    key: ValueKey(food.id),
    padding: const EdgeInsets.only(bottom: 6),
    child: SlideRow(
      name: food.name,
      radius: 20,
      actions: [
        SlideAction(
          label: 'Modifier',
          icon: Icons.edit_outlined,
          onPressed: () => _edit(food),
        ),
        SlideAction(
          label: favoritesOnly ? 'Retirer' : 'Supprimer',
          icon: Icons.delete_outline_rounded,
          dark: true,
          onPressed: () => favoritesOnly
              ? _toggleFavorite(food, favorite)
              : _delete(food, favorite),
        ),
      ],
      builder: (menu) => ColoredBox(
        color: Palette.blanc,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 2, 8),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  // « Modifier » reste dans le menu pour les lecteurs d'écran.
                  excludeFromSemantics: true,
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _edit(food),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(food.name, style: body(15, weight: 700)),
                      Text(
                        '${formatNumber(food.macros.calories)} kcal pour 100 '
                        '${unitLabel(food.nutritionBasis.unit)}',
                        style: body(13),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: favorite == null
                    ? 'Ajouter ${food.name} aux favoris'
                    : 'Retirer ${food.name} des favoris',
                isSelected: favorite != null,
                onPressed: () => _toggleFavorite(food, favorite),
                icon: const Icon(Icons.star_outline_rounded),
                selectedIcon: const Icon(Icons.star_rounded),
              ),
              menu,
            ],
          ),
        ),
      ),
    ),
  );
}
