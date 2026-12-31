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
import 'food_editor.dart';

class FoodsScreen extends ConsumerStatefulWidget {
  const FoodsScreen({super.key});

  @override
  ConsumerState<FoodsScreen> createState() => _FoodsScreenState();
}

class _FoodsScreenState extends ConsumerState<FoodsScreen> {
  var _query = '';
  var _tab = 0;

  Future<void> _create() async {
    final food = await openFoodEditor(context);
    if (food == null || !mounted) return;
    final repository = ref.read(foodRepositoryProvider);
    final userId = ref.read(userIdProvider);
    await runWithUndo(context, 'Aliment créé', () async {
      await repository.saveFood(food, userId: userId);
      return () => repository.deleteFood(food.id);
    });
  }

  void _toggleFavorite(Food food, FavoriteFood? favorite) {
    final repository = ref.read(favoriteRepositoryProvider);
    final userId = ref.read(userIdProvider);
    if (favorite != null) {
      runWithUndo(context, 'Retiré des favoris', () async {
        await repository.removeFood(userId, food.id);
        return () => repository.addFood(favorite);
      });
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
      });
    }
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
    });
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(foodCatalogProvider);
    return PageFrame(
      title: 'Aliments',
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
        const SizedBox(height: 14),
        if (catalog.hasValue)
          _list(catalog.requireValue)
        else
          LoadState(
            failed: catalog.hasError,
            onRetry: () => ref.invalidate(foodCatalogProvider),
          ),
        const SizedBox(height: 14),
        FilledButton(onPressed: _create, child: const Text('Créer un aliment')),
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
                    favoritesOnly ? 'Aliments favoris' : 'Tous les aliments',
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
                    ? 'Aucun favori. Dans Tous, glisse un aliment et touche '
                          'Favori.'
                    : 'Aucun aliment. Crée le premier avec les valeurs de son '
                          'étiquette.',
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
        if (!favoritesOnly)
          SlideAction(
            label: 'Favori',
            icon: favorite == null
                ? Icons.star_outline_rounded
                : Icons.star_rounded,
            onPressed: () => _toggleFavorite(food, favorite),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(food.name, style: body(15, weight: 700)),
                    Row(
                      children: [
                        if (favorite != null)
                          const Padding(
                            padding: EdgeInsets.only(right: 4),
                            child: Icon(
                              Icons.star_rounded,
                              size: 15,
                              semanticLabel: 'Favori',
                            ),
                          ),
                        Flexible(
                          child: Text(
                            'pour 100 ${unitLabel(food.nutritionBasis.unit)}',
                            style: body(13),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Text(
                '${formatNumber(food.macros.calories)} kcal',
                style: body(14, weight: 700),
              ),
              menu,
            ],
          ),
        ),
      ),
    ),
  );
}
