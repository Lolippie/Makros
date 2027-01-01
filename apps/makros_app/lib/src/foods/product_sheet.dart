import 'package:flutter/material.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';

import '../text.dart';
import '../theme.dart';
import '../widgets/list_box.dart';
import '../widgets/sheet.dart';
import '../widgets/tone.dart';

enum ProductChoice { add, correct }

/// Fiche d'un produit connu, avant de l'ajouter.
class ProductSheet extends StatelessWidget {
  const ProductSheet({super.key, required this.food, required this.known});

  final Food food;

  /// Déjà dans les aliments.
  final bool known;

  @override
  Widget build(BuildContext context) {
    final m = food.macros;
    return SheetFrame(
      title: food.name,
      subtitle:
          '${known ? 'Déjà dans tes aliments. Pour' : 'Pour'} 100 '
          '${unitLabel(food.nutritionBasis.unit)}',
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ToneCard(
              tone: CardTone.lilas,
              padding: const EdgeInsets.fromLTRB(10, 18, 10, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                    child: Text(
                      '${formatNumber(m.calories)} kcal',
                      style: display(36),
                    ),
                  ),
                  for (final (label, value) in [
                    ('Protéines', m.protein),
                    ('Glucides', m.carbohydrates),
                    ('Lipides', m.fat),
                  ])
                    LightRow(title: label, value: '${formatNumber(value)} g'),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (m.exceedsCalories) ...[
              Text(
                'Les calories ne collent pas avec les macros : corrige avec '
                'l’étiquette.',
                style: body(14, weight: 700),
              ),
              const SizedBox(height: 8),
            ],
            if (!known)
              Text(
                'Fiche remplie par des bénévoles : compare avec l’étiquette si '
                'un chiffre t’étonne. $openFoodFactsAttribution',
                style: body(13),
              ),
            if (!known)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () =>
                      Navigator.pop(context, ProductChoice.correct),
                  child: const Text('Corriger les valeurs'),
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
        FilledButton(
          onPressed: () => Navigator.pop(context, ProductChoice.add),
          child: Text(known ? 'Choisir' : 'Ajouter'),
        ),
      ],
    );
  }
}
