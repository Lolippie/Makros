import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_models/models.dart';

import '../data/providers.dart';
import '../nutrients.dart';
import '../text.dart';
import '../theme.dart';
import '../widgets/fields.dart';
import '../widgets/page_frame.dart';
import '../widgets/sheet.dart';
import 'recipes_screen.dart';

/// Choisit un plat enregistré.
class RecipePicker extends ConsumerStatefulWidget {
  const RecipePicker({super.key, required this.subtitle, required this.onPick});

  final String subtitle;

  /// Étape suivante, ouverte par-dessus : faux pour revenir à la liste.
  final Future<bool> Function(Recipe) onPick;

  @override
  ConsumerState<RecipePicker> createState() => _RecipePickerState();
}

class _RecipePickerState extends ConsumerState<RecipePicker> {
  var _query = '';

  Future<void> _pick(Recipe recipe) async {
    if (await widget.onPick(recipe) && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final recipes = ref.watch(recipesProvider);
    return SheetFrame(
      title: 'Ajouter un plat',
      subtitle: widget.subtitle,
      tall: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: 'Rechercher un plat ou un aliment',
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

  bool _matches(Recipe recipe) =>
      matchesSearch(recipe.name, _query) ||
      recipe.ingredients.any((i) => matchesSearch(i.foodName, _query));

  Widget _list(List<Recipe> all) {
    final shown = [
      for (final r in all)
        if (r.ingredients.isNotEmpty && _matches(r)) r,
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
              subtitle: Text(
                [for (final i in recipe.ingredients) i.foodName].join(', '),
                style: body(13),
              ),
              trailing: Text(
                '${formatNumber(n.kcal)} kcal',
                style: body(14, weight: 700),
              ),
              onTap: () => _pick(recipe),
            ),
          ),
        );
      },
    );
  }
}
