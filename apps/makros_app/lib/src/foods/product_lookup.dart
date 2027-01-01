import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';

import '../data/providers.dart';
import '../widgets/sheet.dart';
import 'add_food.dart';
import 'food_editor.dart';
import 'food_sources.dart';
import 'product_sheet.dart';

/// Lit la fiche de [barcode], puis la montre : à ajouter, à compléter ou à
/// créer si le produit est inconnu. Null si l'utilisateur revient en arrière.
///
/// Lève [OpenFoodFactsException] sans connexion, sauf si le produit est déjà
/// dans les aliments. [onLoaded] : la fiche est lue, l'attente est finie.
Future<NewFood?> lookupProduct(
  BuildContext context,
  WidgetRef ref,
  String barcode, {
  required VoidCallback onLoaded,
}) async {
  final result = await ref
      .read(openFoodFactsProvider)
      .lookupBarcode(ref.read(userIdProvider), barcode, save: false);
  if (!context.mounted) return null;
  onLoaded();
  switch (result) {
    case BarcodeFound(:final food, :final fromCache):
      final choice = await openSheet<ProductChoice>(
        context,
        ProductSheet(food: food, known: fromCache),
      );
      if (choice == null || !context.mounted) return null;
      if (choice == ProductChoice.add) {
        return (food: food, source: FoodSource.openFoodFacts, known: fromCache);
      }
      return _edit(
        context,
        FoodDraft.fromFood(food),
        title: 'Corriger les valeurs',
        subtitle:
            'Recopie celles de l’étiquette. Elles restent dans tes aliments, '
            'la fiche Open Food Facts ne change pas.',
      );
    case BarcodeIncomplete(:final product):
      return _edit(
        context,
        FoodDraft.fromProduct(product),
        title: 'Compléter la fiche',
        subtitle: product.missingFields.isEmpty
            ? 'Des valeurs semblent fausses sur Open Food Facts. Vérifie-les '
                  'avec l’étiquette.'
            : 'Il manque des valeurs sur Open Food Facts. Recopie-les depuis '
                  'l’étiquette.',
      );
    case BarcodeNotFound(:final barcode):
      final create = await openSheet<bool>(context, const _UnknownSheet());
      if (create != true || !context.mounted) return null;
      return _edit(context, FoodDraft(barcode: barcode));
  }
}

Future<NewFood?> _edit(
  BuildContext context,
  FoodDraft draft, {
  String? title,
  String? subtitle,
}) async {
  final food = await openSheet<Food>(
    context,
    FoodEditor(draft: draft, title: title, subtitle: subtitle),
  );
  return food == null
      ? null
      : (food: food, source: FoodSource.manual, known: false);
}

class _UnknownSheet extends StatelessWidget {
  const _UnknownSheet();

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: 'Produit inconnu',
    content: const SingleChildScrollView(
      child: Text(
        'Open Food Facts ne connaît pas encore ce produit. Ajoute-le à tes '
        'aliments avec les valeurs de son étiquette : la prochaine fois, le '
        'scan le retrouvera.',
      ),
    ),
    actions: [
      OutlinedButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Retour'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, true),
        child: const Text('L’ajouter'),
      ),
    ],
  );
}
