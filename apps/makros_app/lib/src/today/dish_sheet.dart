import 'package:flutter/material.dart';
import 'package:makros_models/models.dart';

import '../planning/plan_sheets.dart';
import '../widgets/sheet.dart';
import 'meal_fields.dart';

typedef DishResult = ({double servings, Destination destination});

/// Portions et repas d'un plat à ajouter ou à prévoir. N'enregistre rien.
class DishSheet extends StatefulWidget {
  const DishSheet({
    super.key,
    required this.recipe,
    required this.subtitle,
    required this.destination,
    required this.asksEaten,
  });

  final Recipe recipe;
  final String subtitle;
  final Destination destination;
  final bool asksEaten;

  @override
  State<DishSheet> createState() => _DishSheetState();
}

class _DishSheetState extends State<DishSheet> {
  var _servings = 1.0;
  late var _destination = widget.destination;

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: widget.recipe.name,
    subtitle: widget.subtitle,
    content: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PortionsRow(
            value: _servings,
            onChanged: (v) => setState(() => _servings = v),
          ),
          MealFields(
            value: _destination,
            asksEaten: widget.asksEaten,
            onChanged: (d) => setState(() => _destination = d),
          ),
          DishSummary(
            recipe: widget.recipe,
            servings: _servings,
            planned: !_destination.eaten,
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
        onPressed: () => Navigator.pop<DishResult>(context, (
          servings: _servings,
          destination: _destination,
        )),
        child: Text(_destination.saveLabel),
      ),
    ],
  );
}
