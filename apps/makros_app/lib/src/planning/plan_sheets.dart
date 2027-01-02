import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';

import '../data/app_storage.dart';
import '../data/providers.dart';
import '../text.dart';
import '../theme.dart';
import '../today/meal_card.dart';
import '../widgets/sheet.dart';
import '../widgets/tone.dart';
import 'availability.dart';
import 'day_strip.dart';

/// Enregistre [plan], avec annulation.
Future<void> savePlan(
  BuildContext context,
  PlannedMealRepository repository,
  PlannedMeal plan,
) => runWithUndo(
  context,
  'Prévu ${plan.type.destination}, ${dayLabel(plan.date).toLowerCase()}',
  () async {
    await repository.savePlan(plan);
    return () => repository.deletePlan(plan.id);
  },
  aboveButton: true,
);

String _slot(DateTime day, MealType type) =>
    '${dayLabel(day)}, ${type.label.toLowerCase()}';

/// Plat prévu, à enregistrer.
PlannedMeal planDish(
  Recipe recipe, {
  required double servings,
  required DateTime day,
  required MealType type,
}) {
  final now = DateTime.now().toUtc();
  return PlannedMeal(
    id: newUuid(),
    userId: recipe.userId,
    date: day,
    type: type,
    // Gardé si le plat est supprimé plus tard.
    name: recipe.name,
    recipeId: recipe.id,
    recipeServings: servings,
    createdAt: now,
    updatedAt: now,
  );
}

/// Nombre de portions d'un plat, par demi-portion.
class PortionsRow extends StatelessWidget {
  const PortionsRow({super.key, required this.value, required this.onChanged});

  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Material(
    color: Palette.blanc,
    borderRadius: BorderRadius.circular(20),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      child: Row(
        children: [
          Expanded(child: Text('Portions', style: body(15, weight: 700))),
          IconButton(
            tooltip: 'Moins de portions',
            onPressed: value > .5 ? () => onChanged(value - .5) : null,
            icon: const Icon(Icons.remove_rounded),
          ),
          Semantics(
            liveRegion: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 40),
              child: Text(
                formatNumber(value),
                textAlign: TextAlign.center,
                style: body(20, weight: 700),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Plus de portions',
            onPressed: value < 20 ? () => onChanged(value + .5) : null,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
    ),
  );
}

/// Calories du plat, et ce qu'il manque au garde-manger s'il est prévu.
class DishSummary extends ConsumerWidget {
  const DishSummary({
    super.key,
    required this.recipe,
    required this.servings,
    required this.planned,
  });

  final Recipe recipe;
  final double servings;
  final bool planned;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pantry = ref.watch(pantryProvider).value ?? const <PantryItem>[];
    final missing = missingFor(recipe, pantry);
    final macros = recipe.macrosPerServing;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (macros != null)
            Text(
              '${formatNumber(macros.calories * servings)} kcal',
              style: display(26),
            ),
          if (planned) ...[
            const SizedBox(height: 4),
            Text(
              missing.isEmpty
                  ? 'Tu as tout pour une portion.'
                  : '${availabilityText(missing)}. Ce qui manque ira dans ta '
                        'liste de courses.',
            ),
          ],
        ],
      ),
    );
  }
}

String portionsLabel(double servings) =>
    '${formatNumber(servings)} portion${servings >= 2 ? 's' : ''}';

/// Nombre de portions d'un plat prévu. Rend un [PlannedMeal] à enregistrer.
class PortionsSheet extends StatefulWidget {
  const PortionsSheet({
    super.key,
    required this.recipe,
    required this.day,
    required this.type,
  });

  final Recipe recipe;
  final DateTime day;
  final MealType type;

  @override
  State<PortionsSheet> createState() => _PortionsSheetState();
}

class _PortionsSheetState extends State<PortionsSheet> {
  var _servings = 1.0;

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: widget.recipe.name,
    subtitle: _slot(widget.day, widget.type),
    content: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PortionsRow(
            value: _servings,
            onChanged: (v) => setState(() => _servings = v),
          ),
          DishSummary(
            recipe: widget.recipe,
            servings: _servings,
            planned: true,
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
        onPressed: () => Navigator.pop(
          context,
          planDish(
            widget.recipe,
            servings: _servings,
            day: widget.day,
            type: widget.type,
          ),
        ),
        child: const Text('Prévoir'),
      ),
    ],
  );
}

/// Jour et repas d'un plat choisi depuis le garde-manger. Rend un
/// [PlannedMeal] à enregistrer.
class WhenSheet extends ConsumerStatefulWidget {
  const WhenSheet({super.key, required this.recipe});

  final Recipe recipe;

  @override
  ConsumerState<WhenSheet> createState() => _WhenSheetState();
}

class _WhenSheetState extends ConsumerState<WhenSheet> {
  late final _first = ref.read(todayProvider);
  late var _day = _first;

  Future<void> _pick(MealType type) async {
    final plan = await openSheet<PlannedMeal>(
      context,
      PortionsSheet(recipe: widget.recipe, day: _day, type: type),
    );
    if (plan != null && mounted) Navigator.pop(context, plan);
  }

  @override
  Widget build(BuildContext context) {
    final plans = ref.watch(plansProvider(_first)).value ?? const [];
    return SheetFrame(
      title: 'Quand le manger ?',
      subtitle: widget.recipe.name,
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DayStrip(
              first: _first,
              plans: plans,
              isSelected: (d) => d == _day,
              onSelected: (d) => setState(() => _day = d),
            ),
            const SizedBox(height: 14),
            for (final type in mealsOfDay)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ToneCard(
                  tone: toneOf(type),
                  radius: 22,
                  bubbles: false,
                  child: Semantics(
                    button: true,
                    child: InkWell(
                      onTap: () => _pick(type),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 60),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        alignment: Alignment.center,
                        child: SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            children: [
                              Text(type.label, style: display(20)),
                              Text(
                                plans.any(
                                      (p) => p.date == _day && p.type == type,
                                    )
                                    ? 'Déjà prévu'
                                    : 'Rien de prévu',
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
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
      ],
    );
  }
}
