import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart' hide dayLabel;

import '../data/app_storage.dart';
import '../data/providers.dart';
import '../shopping/period_sheet.dart';
import '../text.dart';
import '../theme.dart';
import '../today/meal_card.dart';
import '../widgets/page_frame.dart';
import '../widgets/sheet.dart';
import '../widgets/tone.dart';
import 'day_strip.dart';
import 'plan_sheets.dart';

/// Jour affiché dans la semaine ; null pour aujourd'hui.
class PlannedDayNotifier extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  void show(DateTime day) => state = day;
}

final plannedDayProvider = NotifierProvider<PlannedDayNotifier, DateTime?>(
  PlannedDayNotifier.new,
);

class WeekScreen extends ConsumerWidget {
  const WeekScreen({super.key, required this.onShopping});

  /// Ouvre les courses, une fois la liste créée.
  final VoidCallback onShopping;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final day = ref.watch(plannedDayProvider) ?? today;
    final monday = day.subtract(Duration(days: day.weekday - 1));
    final sunday = monday.add(const Duration(days: 6));
    final plans = ref.watch(plansProvider(monday));
    final recipes = ref.watch(recipesProvider);
    void show(DateTime d) => ref.read(plannedDayProvider.notifier).show(d);
    return PageFrame(
      title: 'Semaine de repas',
      action: FilledButton(
        onPressed: () =>
            prepareShopping(context, ref, first: monday, onCreated: onShopping),
        child: const Text('Préparer mes courses'),
      ),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Semaine précédente',
              onPressed: () => show(day.subtract(const Duration(days: 7))),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Text(
                periodLabel(monday, sunday),
                textAlign: TextAlign.center,
                style: body(15, weight: 700),
              ),
            ),
            IconButton(
              tooltip: 'Semaine suivante',
              onPressed: () => show(day.add(const Duration(days: 7))),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        const SizedBox(height: 8),
        DayStrip(
          first: monday,
          plans: plans.value ?? const [],
          isSelected: (d) => d == day,
          onSelected: show,
        ),
        const SizedBox(height: 18),
        if (plans.hasValue && recipes.hasValue)
          ..._day(
            context,
            ref,
            day,
            [
              for (final p in plans.requireValue)
                if (p.date == day) p,
            ],
            {for (final r in recipes.requireValue) r.id: r},
            canEat: !day.isAfter(today),
          )
        else
          LoadState(
            failed: plans.hasError || recipes.hasError,
            onRetry: () {
              ref
                ..invalidate(plansProvider(monday))
                ..invalidate(recipesProvider);
            },
          ),
      ],
    );
  }

  List<Widget> _day(
    BuildContext context,
    WidgetRef ref,
    DateTime day,
    List<PlannedMeal> plans,
    Map<String, Recipe> recipes, {
    required bool canEat,
  }) => [
    Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 12,
        children: [
          Semantics(
            header: true,
            child: Text(dayLabel(day), style: display(24)),
          ),
          Text(
            plans.isEmpty
                ? 'Rien de prévu'
                : '${formatNumber(_kcal(plans, recipes))} kcal prévues',
            style: body(14, weight: 600),
          ),
        ],
      ),
    ),
    for (final type in mealsOfDay)
      _meal(
        context,
        ref,
        day,
        type,
        [
          for (final p in plans)
            if (p.type == type) p,
        ],
        recipes,
        canEat: canEat,
      ),
  ];

  static double _kcal(List<PlannedMeal> plans, Map<String, Recipe> recipes) =>
      plans.fold(
        0,
        (sum, p) =>
            sum +
            (plannedMealMacros(p, recipe: recipes[p.recipeId])?.calories ?? 0),
      );

  Widget _meal(
    BuildContext context,
    WidgetRef ref,
    DateTime day,
    MealType type,
    List<PlannedMeal> plans,
    Map<String, Recipe> recipes, {
    required bool canEat,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: ToneCard(
      tone: toneOf(type),
      padding: const EdgeInsets.fromLTRB(10, 20, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(type.label, style: display(25)),
                      ),
                      if (plans.isEmpty) const Text('Rien de prévu.'),
                    ],
                  ),
                ),
                if (plans.isNotEmpty)
                  MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          formatNumber(_kcal(plans, recipes)),
                          style: display(36, tracking: -.04, height: .95),
                        ),
                        Text('kcal', style: body(13, weight: 600)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          for (final plan in plans)
            _PlanTile(
              key: ValueKey(plan.id),
              plan: plan,
              recipe: recipes[plan.recipeId],
              tone: toneOf(type),
              canEat: canEat,
            ),
          FilledButton(
            onPressed: () async {
              final repository = ref.read(plannedMealRepositoryProvider);
              final plan = await openSheet<PlannedMeal>(
                context,
                PlanPicker(day: day, type: type),
              );
              if (plan == null || !context.mounted) return;
              await savePlan(context, repository, plan);
            },
            style: FilledButton.styleFrom(
              backgroundColor: Palette.creme,
              foregroundColor: Palette.encre,
            ),
            child: Text(
              'Ajouter un élément',
              semanticsLabel: 'Ajouter un élément : ${type.label}',
            ),
          ),
        ],
      ),
    ),
  );
}

class _PlanTile extends ConsumerWidget {
  const _PlanTile({
    super.key,
    required this.plan,
    required this.recipe,
    required this.tone,
    required this.canEat,
  });

  final PlannedMeal plan;
  final Recipe? recipe;
  final CardTone tone;
  final bool canEat;

  bool get _lost => plan.recipeId != null && recipe == null;

  String get _name =>
      recipe?.name ??
      plan.name ??
      [for (final i in plan.items) i.foodName].join(', ');

  String get _detail {
    if (_lost) return 'Plat supprimé, non compté';
    return [
      if (plan.recipeServings case final servings?) portionsLabel(servings),
      for (final i in plan.items) quantityLabel(i),
    ].join(', ');
  }

  void _toggleEaten(BuildContext context, WidgetRef ref) {
    final repository = ref.read(plannedMealRepositoryProvider);
    Future<void> eat() => repository.markEaten(
      plan.id,
      mealFromPlan(
        plan,
        recipe: recipe,
        mealId: newUuid(),
        newItemId: newUuid,
        now: DateTime.now().toUtc(),
      ),
    );
    Future<void> undo() => repository.unmarkEaten(plan.id);
    final eaten = plan.isEaten;
    runWithUndo(
      context,
      eaten ? 'Retiré de ton journal' : 'Ajouté à ton journal',
      () async {
        await (eaten ? undo() : eat());
        return eaten ? eat : undo;
      },
      aboveButton: true,
    );
  }

  void _remove(BuildContext context, WidgetRef ref) {
    final repository = ref.read(plannedMealRepositoryProvider);
    runWithUndo(
      context,
      plan.recipeId == null ? 'Aliment retiré' : 'Plat retiré',
      () async {
        await repository.deletePlan(plan.id);
        return () => repository.savePlan(plan);
      },
      aboveButton: true,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eaten = plan.isEaten;
    final fill = tone.foreground;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: tone.inner,
        borderRadius: BorderRadius.circular(20),
        child: OnTone(
          tone: tone,
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsets.fromLTRB(14, 7, 6, 7),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_name, style: body(15, weight: 700)),
                      Text(_detail, style: body(13)),
                    ],
                  ),
                ),
                if (eaten || (canEat && !_lost))
                  Semantics(
                    button: true,
                    toggled: eaten,
                    label: 'Mangé : $_name',
                    excludeSemantics: true,
                    onTap: () => _toggleEaten(context, ref),
                    child: Material(
                      color: eaten ? fill : Colors.transparent,
                      shape: StadiumBorder(side: BorderSide(color: fill)),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _toggleEaten(context, ref),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 44),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (eaten) ...[
                                Icon(
                                  Icons.check_rounded,
                                  size: 16,
                                  color: _onFill,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Text(
                                'Mangé',
                                style: body(
                                  13,
                                  weight: 700,
                                ).copyWith(color: eaten ? _onFill : fill),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: 'Retirer $_name',
                  onPressed: () => _remove(context, ref),
                  iconSize: 21,
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Color get _onFill =>
      tone.foreground == Palette.creme ? Palette.encre : Palette.creme;
}
