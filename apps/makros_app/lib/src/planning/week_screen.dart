import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_models/models.dart';

import '../data/providers.dart';
import '../shopping/period_sheet.dart';
import '../text.dart';
import '../theme.dart';
import '../today/day_entry.dart';
import '../widgets/list_box.dart';
import '../widgets/page_frame.dart';
import 'day_strip.dart';

/// Vue d'une semaine, ouverte par-dessus « Mes repas ». Rend le jour touché.
class WeekScreen extends ConsumerStatefulWidget {
  const WeekScreen({super.key, required this.day, required this.onShopping});

  /// Jour dont la semaine s'affiche d'abord.
  final DateTime day;

  /// Ouvre les courses, une fois la liste créée.
  final VoidCallback onShopping;

  @override
  ConsumerState<WeekScreen> createState() => _WeekScreenState();
}

class _WeekScreenState extends ConsumerState<WeekScreen> {
  late var _monday = widget.day.subtract(
    Duration(days: widget.day.weekday - 1),
  );

  void _move(int weeks) =>
      setState(() => _monday = _monday.add(Duration(days: 7 * weeks)));

  Future<void> _shop() => prepareShopping(
    context,
    ref,
    first: _monday,
    onCreated: () {
      if (mounted) Navigator.pop(context);
      widget.onShopping();
    },
  );

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    final sunday = _monday.add(const Duration(days: 6));
    final period = (from: _monday, to: sunday);
    final logged = ref.watch(loggedMealsProvider(period));
    final recipes = ref.watch(recipesProvider);
    return Scaffold(
      body: PageFrame(
        title: 'Ma semaine',
        back: true,
        action: FilledButton(
          onPressed: _shop,
          child: const Text('Préparer mes courses'),
        ),
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Semaine précédente',
                onPressed: () => _move(-1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    periodLabel(_monday, sunday),
                    textAlign: TextAlign.center,
                    style: body(15, weight: 700),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Semaine suivante',
                onPressed: () => _move(1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (logged.hasValue && recipes.hasValue) ...[
            for (var i = 0; i < 7; i++)
              _day(_monday.add(Duration(days: i)), today, logged.requireValue, {
                for (final r in recipes.requireValue) r.id: r,
              }),
            const Padding(
              padding: EdgeInsets.fromLTRB(6, 6, 6, 0),
              child: Text(
                'Une bande par repas : entière quand il est mangé, à moitié '
                'quand il est prévu.',
              ),
            ),
          ] else
            LoadState(
              failed: logged.hasError || recipes.hasError,
              onRetry: () {
                ref
                  ..invalidate(loggedMealsProvider(period))
                  ..invalidate(recipesProvider);
              },
            ),
        ],
      ),
    );
  }

  Widget _day(
    DateTime day,
    DateTime today,
    LoggedMeals week,
    Map<String, Recipe> recipes,
  ) {
    final logged = (
      meals: [
        for (final m in week.meals)
          if (m.date == day) m,
      ],
      plans: [
        for (final p in week.plans)
          if (p.date == day) p,
      ],
    );
    final eaten = <MealType>{}, planned = <MealType>{};
    var eatenKcal = 0.0, plannedKcal = 0.0;
    for (final type in mealsOfDay) {
      for (final e in entriesOf(logged, recipes, type)) {
        if (e.isPlanned) {
          planned.add(type);
          plannedKcal += e.nutrients.kcal;
        } else {
          eaten.add(type);
          eatenKcal += e.nutrients.kcal;
        }
      }
    }
    final past = day.isBefore(today);
    final parts = [
      if (eaten.isNotEmpty) '${formatNumber(eatenKcal)} kcal mangées',
      if (planned.isNotEmpty && !past)
        '${formatNumber(plannedKcal)} kcal prévues',
    ];
    final isToday = day == today;
    return LightRow(
      title: '${dayLabel(day)}${isToday ? ', aujourd’hui' : ''}',
      detail: parts.isNotEmpty
          ? parts.join(', ')
          : past
          ? 'Rien de noté'
          : 'Rien de prévu',
      color: isToday ? Palette.lilas : Palette.blanc,
      leading: MealDisc(eaten: eaten, planned: planned, size: 38),
      mark: const Icon(Icons.chevron_right_rounded),
      onTap: () => Navigator.pop(context, day),
    );
  }
}
