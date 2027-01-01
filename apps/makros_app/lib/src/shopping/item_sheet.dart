import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import '../data/providers.dart';
import '../foods/add_food.dart';
import '../text.dart';
import '../widgets/list_box.dart';
import '../widgets/page_frame.dart';
import '../widgets/sheet.dart';

/// Remplaçant choisi ; null pour retirer l'article.
typedef ItemChoice = ({Food? replacement});

/// Article introuvable : remplaçants proches, ou retrait de la liste.
class ItemSheet extends ConsumerStatefulWidget {
  const ItemSheet({super.key, required this.list, required this.item});

  final ShoppingList list;
  final ShoppingItem item;

  @override
  ConsumerState<ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends ConsumerState<ItemSheet> {
  late Future<ItemAlternatives> _alternatives = _load();

  Future<ItemAlternatives> _load() => ref
      .read(shoppingAlternativesProvider)
      .alternatives(
        widget.list.userId,
        widget.list.id,
        widget.item.id,
        today: ref.read(todayProvider),
      );

  Future<void> _scan() async {
    final food = await scanFood(context, ref);
    if (food != null && mounted) {
      Navigator.pop<ItemChoice>(context, (replacement: food));
    }
  }

  String? _quantity(Food food) {
    final replaced = replaceShoppingItem(
      widget.item,
      food,
      now: DateTime.now().toUtc(),
    );
    final quantity = replaced.quantity;
    return quantity == null
        ? null
        : '${formatNumber(quantity)} ${unitLabel(replaced.unit!)}';
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _alternatives,
    builder: (context, snapshot) {
      final found = snapshot.data?.local ?? const <FoodAlternative>[];
      return SheetFrame(
        title: widget.item.name,
        subtitle: !widget.item.isFood
            ? 'Un article écrit par toi.'
            : found.isNotEmpty
            ? 'Introuvable en magasin ? Choisis un remplaçant proche. Tes '
                  'plats enregistrés ne changent pas.'
            : snapshot.hasData
            ? 'Pas de remplaçant proche parmi tes aliments.'
            : null,
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!snapshot.hasData)
                LoadState(
                  failed: snapshot.hasError,
                  onRetry: () => setState(() => _alternatives = _load()),
                ),
              for (final a in found)
                LightRow(
                  title: a.food.name,
                  detail:
                      '${formatNumber(a.food.macros.calories)} kcal pour 100 '
                      '${unitLabel(a.food.nutritionBasis.unit)}',
                  value: _quantity(a.food),
                  onTap: () =>
                      Navigator.pop<ItemChoice>(context, (replacement: a.food)),
                ),
              const SizedBox(height: 2),
              if (widget.item.isFood) ...[
                OutlinedButton(
                  onPressed: _scan,
                  child: const Text('Scanner un autre produit'),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton(
                onPressed: () =>
                    Navigator.pop<ItemChoice>(context, (replacement: null)),
                child: const Text('Retirer de la liste'),
              ),
            ],
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Retour'),
          ),
        ],
      );
    },
  );
}
