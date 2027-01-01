import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_models/models.dart';

import '../data/providers.dart';
import '../nutrients.dart';
import '../text.dart';
import '../theme.dart';
import '../widgets/sheet.dart';
import '../widgets/tone.dart';
import 'meal_card.dart';

/// Demande à quel repas ajouter [what]. Aucun n'est choisi d'avance.
Future<MealType?> askMeal(
  BuildContext context, {
  required String what,
  bool several = false,
}) => openSheet<MealType>(context, _MealChoice(what: what, several: several));

class _MealChoice extends ConsumerWidget {
  const _MealChoice({required this.what, required this.several});

  final String what;
  final bool several;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meals = ref.watch(journalProvider).value ?? const <Meal>[];
    return SheetFrame(
      title: 'À quel repas ${several ? 'les ' : 'l’'}ajouter ?',
      subtitle: what,
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final type in mealsOfDay) _meal(context, meals, type),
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

  Widget _meal(BuildContext context, List<Meal> meals, MealType type) {
    final entries = JournalService.entries(meals, type);
    final kcal = Nutrients([for (final e in entries) ...e.items]).kcal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ToneCard(
        tone: toneOf(type),
        radius: 22,
        bubbles: false,
        child: Semantics(
          button: true,
          child: InkWell(
            onTap: () => Navigator.pop(context, type),
            child: Container(
              constraints: const BoxConstraints(minHeight: 72),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              alignment: Alignment.center,
              child: SizedBox(
                width: double.infinity,
                // Gros caractères : les calories passent à la ligne.
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  children: [
                    Text(type.label, style: display(22)),
                    Text(
                      entries.isEmpty
                          ? 'Rien de noté'
                          : '${formatNumber(kcal)} kcal',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
