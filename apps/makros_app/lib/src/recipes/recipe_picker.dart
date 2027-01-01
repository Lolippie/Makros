import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_models/models.dart';

import '../data/providers.dart';
import '../nutrients.dart';
import '../text.dart';
import '../theme.dart';
import '../today/meal_choice.dart';
import '../widgets/fields.dart';
import '../widgets/page_frame.dart';
import '../widgets/sheet.dart';
import 'recipes_screen.dart';

typedef RecipeChoice = ({Recipe recipe, MealType type});

/// Choisit un plat enregistré et le repas où l'ajouter.
class RecipePicker extends ConsumerStatefulWidget {
  const RecipePicker({super.key, this.type});

  /// Repas de destination ; demandé après le choix du plat s'il manque.
  final MealType? type;

  @override
  ConsumerState<RecipePicker> createState() => _RecipePickerState();
}

class _RecipePickerState extends ConsumerState<RecipePicker> {
  var _query = '';

  Future<void> _pick(Recipe recipe, Nutrients nutrients) async {
    final type =
        widget.type ??
        await askMeal(
          context,
          what: '${recipe.name}, ${formatNumber(nutrients.kcal)} kcal',
        );
    if (type == null || !mounted) return;
    Navigator.pop<RecipeChoice>(context, (recipe: recipe, type: type));
  }

  @override
  Widget build(BuildContext context) {
    final recipes = ref.watch(recipesProvider);
    return SheetFrame(
      title: 'Ajouter un plat',
      subtitle: switch (widget.type) {
        final type? => 'Touche un plat pour l’ajouter ${type.destination}.',
        null => 'Touche un plat, puis choisis le repas.',
      },
      tall: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: 'Rechercher un plat',
            search: true,
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: recipes.hasValue
                ? _list(recipes.requireValue)
                : LoadState(
                    failed: recipes.hasError,
                    onRetry: () => ref.invalidate(recipesProvider),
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
          onPressed: () => createRecipe(context, ref),
          child: const Text('Créer un plat'),
        ),
      ],
    );
  }

  Widget _list(List<Recipe> all) {
    final shown = [
      for (final r in all)
        if (r.ingredients.isNotEmpty && matchesSearch(r.name, _query)) r,
    ];
    if (shown.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(6),
        child: Text(
          all.isEmpty ? 'Aucun plat. Crée le premier.' : 'Aucun résultat.',
        ),
      );
    }
    return ListView.builder(
      itemCount: shown.length,
      itemBuilder: (context, i) {
        final recipe = shown[i];
        final n = Nutrients(JournalService.servingOf(recipe));
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Material(
            color: Palette.blanc,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              title: Text(recipe.name, style: body(15, weight: 700)),
              subtitle: Text(shortMacros(n), style: body(13)),
              trailing: Text(
                '${formatNumber(n.kcal)} kcal',
                style: body(14, weight: 700),
              ),
              onTap: () => _pick(recipe, n),
            ),
          ),
        );
      },
    );
  }
}
