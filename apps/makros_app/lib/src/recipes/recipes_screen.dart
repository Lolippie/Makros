import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_models/models.dart';

import '../data/app_storage.dart';
import '../data/providers.dart';
import '../foods/items_editor.dart';
import '../nutrients.dart';
import '../text.dart';
import '../theme.dart';
import '../widgets/fields.dart';
import '../widgets/nutrition.dart';
import '../widgets/page_frame.dart';
import '../widgets/sheet.dart';
import '../widgets/slide_row.dart';
import '../widgets/tone.dart';

const _tones = [
  CardTone.lilas,
  CardTone.lavande,
  CardTone.sauge,
  CardTone.foret,
];

/// Compose puis enregistre un nouveau plat.
Future<void> createRecipe(BuildContext context, WidgetRef ref) async {
  final repository = ref.read(recipeRepositoryProvider);
  final userId = ref.read(userIdProvider);
  final result = await openSheet<ItemsResult>(
    context,
    const ItemsEditor(
      title: 'Créer un plat',
      subtitle: 'Donne-lui un nom et choisis ses aliments.',
      items: [],
      asksName: true,
    ),
  );
  if (result == null || !context.mounted) return;
  await runWithUndo(context, 'Plat créé', () async {
    final now = DateTime.now().toUtc();
    final recipe = Recipe(
      id: newUuid(),
      userId: userId,
      name: result.name!,
      ingredients: result.items,
      createdAt: now,
      updatedAt: now,
    );
    await repository.saveRecipe(recipe);
    return () => repository.deleteRecipe(recipe.id);
  });
}

/// Modifie un plat enregistré. Les repas déjà mangés ne changent pas.
Future<void> editRecipe(
  BuildContext context,
  WidgetRef ref,
  Recipe recipe,
) async {
  final repository = ref.read(recipeRepositoryProvider);
  final result = await openSheet<ItemsResult>(
    context,
    ItemsEditor(
      title: 'Modifier le plat',
      subtitle:
          'Les jours prévus suivent la nouvelle recette. Tes repas déjà '
          'mangés ne changent pas.',
      items: recipe.ingredients,
      asksName: true,
      name: recipe.name,
    ),
  );
  if (result == null || !context.mounted) return;
  await runWithUndo(context, 'Plat modifié', () async {
    await repository.saveRecipe(
      Recipe(
        id: recipe.id,
        userId: recipe.userId,
        name: result.name!,
        description: recipe.description,
        ingredients: result.items,
        steps: recipe.steps,
        servings: recipe.servings,
        createdAt: recipe.createdAt,
        updatedAt: recipe.updatedAt,
      ),
    );
    return () => repository.saveRecipe(recipe);
  });
}

class RecipesScreen extends ConsumerStatefulWidget {
  const RecipesScreen({super.key});

  @override
  ConsumerState<RecipesScreen> createState() => _RecipesScreenState();
}

class _RecipesScreenState extends ConsumerState<RecipesScreen> {
  var _query = '';

  void _delete(Recipe recipe) {
    final repository = ref.read(recipeRepositoryProvider);
    runWithUndo(context, 'Plat supprimé', () async {
      await repository.deleteRecipe(recipe.id);
      return () => repository.saveRecipe(recipe);
    });
  }

  @override
  Widget build(BuildContext context) {
    final recipes = ref.watch(recipesProvider);
    return PageFrame(
      title: 'Plats',
      children: [
        LabeledField(
          label: 'Rechercher un plat',
          search: true,
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: 14),
        if (recipes.hasValue)
          ..._cards(recipes.requireValue)
        else
          LoadState(
            failed: recipes.hasError,
            onRetry: () => ref.invalidate(recipesProvider),
          ),
        const SizedBox(height: 2),
        FilledButton(
          onPressed: () => createRecipe(context, ref),
          child: const Text('Créer un plat'),
        ),
      ],
    );
  }

  List<Widget> _cards(List<Recipe> all) {
    final shown = [
      for (final (i, r) in all.indexed)
        if (matchesSearch(r.name, _query)) (r, _tones[i % _tones.length]),
    ];
    if (shown.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 14),
          child: Text(
            all.isEmpty
                ? 'Aucun plat. Crée le premier pour le réutiliser en un geste.'
                : 'Aucun résultat.',
          ),
        ),
      ];
    }
    return [
      SlidableAutoCloseBehavior(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (recipe, tone) in shown)
              Padding(
                key: ValueKey(recipe.id),
                padding: const EdgeInsets.only(bottom: 12),
                child: SlideRow(
                  name: recipe.name,
                  radius: 30,
                  actions: [
                    SlideAction(
                      label: 'Modifier',
                      icon: Icons.edit_outlined,
                      onPressed: () => editRecipe(context, ref, recipe),
                    ),
                    SlideAction(
                      label: 'Supprimer',
                      icon: Icons.delete_outline_rounded,
                      dark: true,
                      onPressed: () => _delete(recipe),
                    ),
                  ],
                  builder: (menu) => GestureDetector(
                    // « Modifier » reste dans le menu pour les lecteurs
                    // d'écran.
                    excludeFromSemantics: true,
                    onTap: () => editRecipe(context, ref, recipe),
                    child: _RecipeCard(recipe: recipe, tone: tone, menu: menu),
                  ),
                ),
              ),
          ],
        ),
      ),
    ];
  }
}

class _RecipeCard extends StatelessWidget {
  const _RecipeCard({
    required this.recipe,
    required this.tone,
    required this.menu,
  });

  final Recipe recipe;
  final CardTone tone;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final items = JournalService.servingOf(recipe);
    final nutrients = Nutrients(items);
    return ToneCard(
      tone: tone,
      radius: 0,
      padding: const EdgeInsets.fromLTRB(10, 20, 10, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Row(
              children: [
                Expanded(child: Text(recipe.name, style: display(25))),
                menu,
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${formatNumber(nutrients.kcal)} kcal',
                  style: display(36, tracking: -.04),
                ),
                if (recipe.servings > 1)
                  Text('Pour 1 portion sur ${recipe.servings}'),
                const SizedBox(height: 10),
                NutrientDetail(nutrients),
                const SizedBox(height: 14),
                Text('Ingrédients', style: display(16)),
                const SizedBox(height: 8),
              ],
            ),
          ),
          for (final item in items) _ingredient(item),
        ],
      ),
    );
  }

  Widget _ingredient(MealItem item) {
    final n = Nutrients([item]);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      decoration: BoxDecoration(
        color: tone.inner,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.foodName, style: body(15, weight: 700)),
                Text(shortMacros(n), style: body(13)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(quantityLabel(item), style: body(14, weight: 700)),
              Text('${formatNumber(n.kcal)} kcal', style: body(13)),
            ],
          ),
        ],
      ),
    );
  }
}
