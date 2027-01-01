import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import '../data/app_storage.dart';
import '../data/providers.dart';
import '../planning/day_strip.dart';
import '../text.dart';
import '../theme.dart';
import '../widgets/page_frame.dart';
import '../widgets/sheet.dart';

typedef _Period = ({DateTime from, DateTime to});

/// Crée la liste des repas prévus, pour des jours à choisir parmi les sept
/// qui suivent [first]. Une liste en cours est remplacée ; ses articles
/// libres encore à acheter passent dans la nouvelle.
Future<void> prepareShopping(
  BuildContext context,
  WidgetRef ref, {
  required DateTime first,
  VoidCallback? onCreated,
}) async {
  final service = ref.read(shoppingServiceProvider);
  final repository = ref.read(shoppingRepositoryProvider);
  final userId = ref.read(userIdProvider);
  final period = await openSheet<_Period>(context, _PeriodSheet(first: first));
  if (period == null || !context.mounted) return;
  await runWithUndo(context, 'Liste créée', () async {
    final previous = (await repository.lists(userId)).firstOrNull;
    final created = (await service.generate(
      userId: userId,
      from: period.from,
      to: period.to,
      name: periodLabel(period.from, period.to),
    )).list;
    if (previous != null) {
      final kept = [
        for (final i in previous.items)
          if (!i.isFood && i.status == ShoppingItemStatus.toBuy)
            freeItem(created.id, i.name),
      ];
      if (kept.isNotEmpty) {
        await repository.saveList(
          withItems(created, [...created.items, ...kept]),
        );
      }
      await repository.deleteList(previous.id);
    }
    onCreated?.call();
    return () async {
      await repository.deleteList(created.id);
      if (previous != null) await repository.saveList(previous);
    };
  }, aboveButton: true);
}

/// Article sans aliment (sel, essuie-tout).
ShoppingItem freeItem(String listId, String name) {
  final now = DateTime.now().toUtc();
  return ShoppingItem(
    id: newUuid(),
    shoppingListId: listId,
    name: name,
    createdAt: now,
    updatedAt: now,
  );
}

ShoppingList withItems(ShoppingList list, List<ShoppingItem> items) =>
    ShoppingList(
      id: list.id,
      userId: list.userId,
      name: list.name,
      description: list.description,
      fromDate: list.fromDate,
      toDate: list.toDate,
      items: items,
      createdAt: list.createdAt,
      updatedAt: DateTime.now().toUtc(),
    );

class _PeriodSheet extends ConsumerStatefulWidget {
  const _PeriodSheet({required this.first});

  final DateTime first;

  @override
  ConsumerState<_PeriodSheet> createState() => _PeriodSheetState();
}

class _PeriodSheetState extends ConsumerState<_PeriodSheet> {
  late DateTime _from;
  late DateTime _to;

  @override
  void initState() {
    super.initState();
    final today = ref.read(todayProvider);
    _to = widget.first.add(const Duration(days: 6));
    // Les jours passés n'ont plus besoin de courses.
    _from = today.isAfter(widget.first) && !today.isAfter(_to)
        ? today
        : widget.first;
  }

  void _pick(DateTime day) => setState(() {
    // Premier jour, puis dernier.
    if (_from == _to && day.isAfter(_from)) {
      _to = day;
    } else {
      _from = _to = day;
    }
  });

  @override
  Widget build(BuildContext context) {
    final plans = ref.watch(plansProvider(widget.first));
    final recipes = ref.watch(recipesProvider);
    final pantry = ref.watch(pantryProvider);
    final current = ref.watch(shoppingProvider).value?.list;
    final ready = plans.hasValue && recipes.hasValue && pantry.hasValue;
    final chosen = [
      for (final p in plans.value ?? const <PlannedMeal>[])
        if (!p.isEaten && !p.date.isBefore(_from) && !p.date.isAfter(_to)) p,
    ];
    final needs = !ready
        ? null
        : shoppingNeeds(
            plans: chosen,
            recipes: {for (final r in recipes.requireValue) r.id: r},
            pantry: pantry.requireValue,
          );
    final count = needs?.toBuy.length ?? 0;
    return SheetFrame(
      title: 'Préparer ma liste',
      subtitle: 'Pour quels jours ?',
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DayStrip(
              first: widget.first,
              plans: plans.value ?? const [],
              isSelected: (d) => !d.isBefore(_from) && !d.isAfter(_to),
              onSelected: _pick,
            ),
            const SizedBox(height: 14),
            if (needs == null)
              LoadState(
                failed: plans.hasError || recipes.hasError || pantry.hasError,
                onRetry: () {
                  ref
                    ..invalidate(plansProvider(widget.first))
                    ..invalidate(recipesProvider)
                    ..invalidate(pantryProvider);
                },
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Touche le premier jour, puis le dernier.'),
                    const SizedBox(height: 14),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        chosen.isEmpty
                            ? 'Aucun repas prévu ces jours-là'
                            : '${_plural(chosen.length, 'repas prévu', 'repas prévus')}, '
                                  '${_plural(count, 'article', 'articles')} '
                                  'à acheter',
                        style: display(22),
                      ),
                    ),
                    if (needs.unresolvedPlanIds.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      const Text('Les plats supprimés ne sont pas comptés.'),
                    ],
                    if (current != null) ...[
                      const SizedBox(height: 10),
                      const Text(
                        'Ta liste en cours sera remplacée. Les articles que '
                        'tu as écrits toi-même sont gardés.',
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: needs == null || needs.needs.isEmpty
              ? null
              : () => Navigator.pop<_Period>(context, (from: _from, to: _to)),
          child: const Text('Créer la liste'),
        ),
      ],
    );
  }
}

String _plural(int count, String one, String many) =>
    '$count ${count > 1 ? many : one}';
