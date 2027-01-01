import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import '../data/app_storage.dart';
import '../data/providers.dart';
import '../foods/food_picker.dart';
import '../pantry/quantities_sheet.dart';
import '../text.dart';
import '../theme.dart';
import '../widgets/list_box.dart';
import '../widgets/page_frame.dart';
import '../widgets/sheet.dart';
import '../widgets/tone.dart';
import 'item_sheet.dart';
import 'period_sheet.dart';

/// Liste de courses : faite depuis les repas prévus, complétée à la main.
class ShoppingScreen extends ConsumerStatefulWidget {
  const ShoppingScreen({super.key});

  @override
  ConsumerState<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends ConsumerState<ShoppingScreen> {
  Future<void> _run(
    String done,
    Future<Future<void> Function()?> Function() f,
  ) => runWithUndo(context, done, f, aboveButton: true);

  Future<void> _save(String done, ShoppingList before, ShoppingList after) {
    final repository = ref.read(shoppingRepositoryProvider);
    return _run(done, () async {
      await repository.saveList(after);
      return () => repository.saveList(before);
    });
  }

  Future<void> _startEmpty() {
    final repository = ref.read(shoppingRepositoryProvider);
    final now = DateTime.now().toUtc();
    final list = ShoppingList(
      id: newUuid(),
      userId: ref.read(userIdProvider),
      name: 'Ma liste',
      createdAt: now,
      updatedAt: now,
    );
    return _run('Liste créée', () async {
      await repository.saveList(list);
      return () => repository.deleteList(list.id);
    });
  }

  Future<void> _toggle(ShoppingItem item) async {
    final repository = ref.read(shoppingRepositoryProvider);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    try {
      await repository.setStatus(
        item.id,
        item.status == ShoppingItemStatus.purchased
            ? ShoppingItemStatus.toBuy
            : ShoppingItemStatus.purchased,
      );
    } catch (error, stack) {
      if (!mounted) return;
      await _run('', () => Future.error(error, stack));
    }
  }

  Future<void> _add(ShoppingList list) async {
    var quantities = const <double?>[];
    final selection = await openSheet<FoodSelection>(
      context,
      FoodPicker(
        title: 'Ajouter à mes courses',
        subtitle: 'Tes aliments, ou ce que tu veux : sel, essuie-tout…',
        present: {
          for (final i in list.items)
            if (_visible(i)) ?i.foodId,
        },
        presentLabel: 'Déjà dans la liste',
        allowNames: true,
        onContinue: (selection) async {
          final result = await openSheet<List<double?>>(
            context,
            QuantitiesSheet(
              subtitle: 'Facultatif : laisse vide si tu ne sais pas.',
              lines: [
                for (final f in selection.foods)
                  (name: f.name, unit: unitLabel(f.nutritionBasis.unit)),
                for (final n in selection.names) (name: n, unit: null),
              ],
            ),
          );
          if (result == null) return false;
          quantities = result;
          return true;
        },
      ),
    );
    if (selection == null || !mounted) return;
    final now = DateTime.now().toUtc();
    final added = [
      for (final (i, f) in selection.foods.indexed)
        ShoppingItem(
          id: newUuid(),
          shoppingListId: list.id,
          foodId: f.id,
          name: f.name,
          nutritionBasis: f.nutritionBasis,
          macrosPer100: f.macros,
          servingSize: f.servingSize,
          quantity: quantities[i],
          unit: quantities[i] == null ? null : f.nutritionBasis.unit,
          createdAt: now,
          updatedAt: now,
        ),
      for (final n in selection.names) freeItem(list.id, n),
    ];
    await _save(
      added.length > 1 ? '${added.length} articles ajoutés' : 'Article ajouté',
      list,
      withItems(list, [...list.items, ...added]),
    );
  }

  /// Aliment supposé en stock, finalement à acheter.
  Future<void> _addNeed(ShoppingList list, ShoppingNeed need) {
    final now = DateTime.now().toUtc();
    final step = need.unit == QuantityUnit.serving ? 1.0 : 5.0;
    return _save(
      '${need.foodName} ajouté à la liste',
      list,
      withItems(list, [
        ...list.items,
        ShoppingItem(
          id: newUuid(),
          shoppingListId: list.id,
          foodId: need.foodId,
          name: need.foodName,
          nutritionBasis: need.nutritionBasis,
          macrosPer100: need.macrosPer100,
          servingSize: need.servingSize,
          quantity: (need.needed / step - 1e-9).ceilToDouble() * step,
          unit: need.unit,
          createdAt: now,
          updatedAt: now,
        ),
      ]),
    );
  }

  Future<void> _options(ShoppingList list, ShoppingItem item) async {
    final choice = await openSheet<ItemChoice>(
      context,
      ItemSheet(list: list, item: item),
    );
    if (choice == null || !mounted) return;
    final food = choice.replacement;
    if (food == null) {
      return _save(
        'Article retiré',
        list,
        withItems(list, [
          for (final i in list.items)
            if (i.id != item.id) i,
        ]),
      );
    }
    final service = ref.read(shoppingAlternativesProvider);
    final repository = ref.read(shoppingRepositoryProvider);
    final plans = ref.read(plannedMealRepositoryProvider);
    final from = list.fromDate;
    final before = {
      if (from != null)
        for (final p in await plans.plansBetween(
          list.userId,
          from,
          list.toDate!,
        ))
          p.id: p,
    };
    if (!mounted) return;
    await _run('Article remplacé', () async {
      final result = await service.replace(list.userId, list.id, item.id, food);
      return () async {
        await repository.saveList(list);
        for (final p in result.changedPlans) {
          await plans.savePlan(before[p.id]!);
        }
      };
    });
  }

  Future<void> _putAway(ShoppingList list) {
    final service = ref.read(shoppingServiceProvider);
    final repository = ref.read(shoppingRepositoryProvider);
    final pantry = ref.read(pantryRepositoryProvider);
    return _run('Rangé au garde-manger', () async {
      final before = {
        for (final p in await pantry.items(list.userId)) p.foodId: p,
      };
      final report = await service.putAway(list.userId, list.id);
      // Ce qui est acheté quitte la liste ; une liste finie disparaît.
      final left = [
        for (final i in list.items)
          if (i.status != ShoppingItemStatus.purchased) i,
      ];
      if (left.any(_visible)) {
        await repository.saveList(withItems(list, left));
      } else {
        await repository.deleteList(list.id);
      }
      return () async {
        for (final p in report.pantry) {
          final old = before[p.foodId];
          old == null
              ? await pantry.removeItem(list.userId, p.foodId)
              : await pantry.setItem(old);
        }
        await repository.saveList(list);
      };
    });
  }

  static bool _visible(ShoppingItem i) =>
      i.status != ShoppingItemStatus.cancelled && i.addedToPantryAt == null;

  @override
  Widget build(BuildContext context) {
    final shopping = ref.watch(shoppingProvider);
    final list = shopping.value?.list;
    final taken = [
      for (final i in list?.items ?? const <ShoppingItem>[])
        if (_visible(i) && i.status == ShoppingItemStatus.purchased) i,
    ];
    return PageFrame(
      title: 'Courses',
      action: list == null
          ? null
          : FilledButton(
              onPressed: taken.isEmpty ? null : () => _putAway(list),
              style: FilledButton.styleFrom(
                // Opaque : la liste défile dessous.
                disabledBackgroundColor: const Color(0xFFD5D6CC),
              ),
              child: Text(
                taken.isEmpty
                    ? 'Ranger au garde-manger'
                    : 'Ranger au garde-manger (${taken.length})',
              ),
            ),
      children: !shopping.hasValue
          ? [
              LoadState(
                failed: shopping.hasError,
                onRetry: () => ref.invalidate(shoppingProvider),
              ),
            ]
          : list == null
          ? [_empty()]
          : _content(list, shopping.requireValue.plans, taken),
    );
  }

  Widget _empty() => ListBox(
    tone: CardTone.lavande,
    title: 'Aucune liste',
    text:
        'Makros la prépare depuis tes plats prévus et enlève ce que tu as déjà '
        'chez toi. Tu peux ensuite ajouter ce que tu veux.',
    children: [
      FilledButton(
        onPressed: () =>
            prepareShopping(context, ref, first: ref.read(todayProvider)),
        child: const Text('Préparer ma liste'),
      ),
      const SizedBox(height: 8),
      _lightButton('Partir d’une liste vide', _startEmpty),
      const SizedBox(height: 6),
    ],
  );

  Widget _lightButton(String label, VoidCallback onPressed) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: Palette.creme,
      foregroundColor: Palette.encre,
    ),
    child: Text(label),
  );

  List<Widget> _content(
    ShoppingList list,
    List<PlannedMeal> plans,
    List<ShoppingItem> taken,
  ) {
    final recipes = {
      for (final r in ref.watch(recipesProvider).value ?? const <Recipe>[])
        r.id: r,
    };
    final pantry = ref.watch(pantryProvider).value ?? const <PantryItem>[];
    final left = [
      for (final i in list.items)
        if (_visible(i) && i.status != ShoppingItemStatus.purchased) i,
    ];
    final total = left.length + taken.length;
    final listed = {
      for (final i in [...left, ...taken]) ?i.foodId,
    };
    final toCheck = [
      for (final n in shoppingNeeds(
        plans: plans,
        recipes: recipes,
        pantry: pantry,
      ).needs)
        if (n.assumedCovered && !listed.contains(n.foodId)) n,
    ];
    final uses = _usesByFood(plans, recipes);
    Widget row(ShoppingItem i) => _ItemRow(
      item: i,
      detail: uses[i.foodId]?.join(', ') ?? 'Ajouté par toi',
      onToggle: () => _toggle(i),
      onOptions: i.status == ShoppingItemStatus.purchased
          ? null
          : () => _options(list, i),
    );
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 12,
          children: [
            Semantics(header: true, child: Text(list.name, style: display(24))),
            Text('${taken.length} sur $total', style: body(14, weight: 600)),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
        child: LinearProgressIndicator(
          value: total == 0 ? 0 : taken.length / total,
          minHeight: 10,
          borderRadius: BorderRadius.circular(9),
          color: Palette.sauge,
          backgroundColor: Palette.encre.withValues(alpha: .12),
          semanticsLabel: 'Articles pris',
        ),
      ),
      ListBox(
        tone: CardTone.lavande,
        title: 'À prendre',
        count: left.length,
        children: [
          if (left.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 14),
              child: Text(total == 0 ? 'Rien à acheter.' : 'Tout est pris.'),
            ),
          for (final i in left) row(i),
          const SizedBox(height: 2),
          _lightButton('Ajouter des articles', () => _add(list)),
          const SizedBox(height: 6),
        ],
      ),
      if (taken.isNotEmpty)
        ListBox(
          tone: CardTone.sauge,
          title: 'Dans le panier',
          count: taken.length,
          children: [for (final i in taken) row(i)],
        ),
      if (toCheck.isNotEmpty)
        ListBox(
          tone: CardTone.lilas,
          title: 'À vérifier chez toi',
          text:
              'En stock, mais sans quantité connue. S’il n’y en a plus assez, '
              'ajoute-les.',
          children: [
            for (final n in toCheck)
              LightRow(
                title: n.foodName,
                value: 'Ajouter',
                onTap: () => _addNeed(list, n),
              ),
          ],
        ),
    ];
  }

  /// Plats ou repas prévus qui demandent chaque aliment.
  static Map<String, Set<String>> _usesByFood(
    List<PlannedMeal> plans,
    Map<String, Recipe> recipes,
  ) {
    final uses = <String, Set<String>>{};
    for (final p in plans) {
      if (p.isEaten) continue;
      final recipe = recipes[p.recipeId];
      for (final i in recipe?.ingredients ?? const <MealItem>[]) {
        (uses[i.foodId] ??= {}).add(recipe!.name);
      }
      for (final i in p.items) {
        (uses[i.foodId] ??= {}).add(p.type.label);
      }
    }
    return uses;
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.item,
    required this.detail,
    required this.onToggle,
    required this.onOptions,
  });

  final ShoppingItem item;
  final String detail;
  final VoidCallback onToggle;
  final VoidCallback? onOptions;

  @override
  Widget build(BuildContext context) {
    final taken = item.status == ShoppingItemStatus.purchased;
    return Semantics(
      checked: taken,
      child: LightRow(
        key: ValueKey(item.id),
        title: item.name,
        detail: detail,
        value: switch (item.quantity) {
          null => null,
          final q => '${formatNumber(q)} ${unitLabel(item.unit!)}',
        },
        struck: taken,
        onTap: onToggle,
        leading: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: taken ? Palette.encre : null,
            border: Border.all(color: Palette.encre, width: 2),
            borderRadius: BorderRadius.circular(9),
          ),
          child: taken
              ? const Icon(Icons.check_rounded, size: 20, color: Palette.creme)
              : null,
        ),
        trailing: onOptions == null
            ? null
            : IconButton(
                tooltip: 'Options pour ${item.name}',
                onPressed: onOptions,
                icon: const Icon(Icons.more_horiz_rounded),
              ),
      ),
    );
  }
}
