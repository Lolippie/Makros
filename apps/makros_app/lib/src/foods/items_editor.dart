import 'package:flutter/material.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_models/models.dart';

import '../data/app_storage.dart';
import '../nutrients.dart';
import '../text.dart';
import '../theme.dart';
import '../today/meal_fields.dart';
import '../widgets/fields.dart';
import '../widgets/nutrition.dart';
import '../widgets/sheet.dart';
import 'food_picker.dart';

typedef ItemsResult = ({
  List<MealItem> items,
  String? name,
  Destination? destination,
});

/// Ingrédient à ajuster ensuite : la quantité de [last] si elle vaut encore
/// pour cet aliment, sinon 100 g ou 100 ml.
MealItem newItem(Food food, {MealItem? last}) => MealItem.fromFood(
  id: newUuid(),
  food: food,
  quantity:
      last != null &&
          last.hasCompatibleUnit &&
          last.nutritionBasis == food.nutritionBasis
      ? last.baseQuantity
      : 100,
);

/// Règle des quantités : d'un aliment seul, d'un plat du jour, d'aliments à
/// ajouter ou d'un plat enregistré. N'enregistre rien.
class ItemsEditor extends StatefulWidget {
  const ItemsEditor({
    super.key,
    required this.title,
    required this.subtitle,
    required this.items,
    this.canChangeList = true,
    this.asksName = false,
    this.name = '',
    this.destination,
    this.asksEaten = false,
    this.saveLabel = 'Enregistrer',
  });

  final String title;
  final String subtitle;
  final List<MealItem> items;

  /// Faux : une seule quantité à changer.
  final bool canChangeList;

  /// Demande le nom du plat.
  final bool asksName;

  /// Nom de départ du plat.
  final String name;

  /// Repas proposé ; null s'il n'y en a pas à choisir.
  final Destination? destination;

  /// Demande si c'est déjà mangé.
  final bool asksEaten;
  final String saveLabel;

  @override
  State<ItemsEditor> createState() => _ItemsEditorState();
}

class _Line {
  _Line(this.item)
    : field = TextEditingController(text: formatInput(item.quantity));

  final MealItem item;
  final TextEditingController field;

  double get quantity => parseNumber(field.text) ?? 0;

  // Non retouchée, la quantité garde sa précision d'origine.
  MealItem get value => field.text == formatInput(item.quantity)
      ? item
      : JournalService.withQuantity(item, quantity);
}

class _ItemsEditorState extends State<ItemsEditor> {
  late final List<_Line> _lines = [for (final i in widget.items) _Line(i)];
  late final _name = TextEditingController(text: widget.name);
  late Destination? _destination = widget.destination;

  @override
  void dispose() {
    _name.dispose();
    for (final l in _lines) {
      l.field.dispose();
    }
    super.dispose();
  }

  void _step(_Line line, int direction) {
    final step = line.item.unit == QuantityUnit.serving ? 1 : 10;
    final next = line.quantity + step * direction;
    setState(() => line.field.text = formatInput(next < 1 ? 1 : next));
  }

  void _remove(_Line line) {
    setState(() => _lines.remove(line));
    // Le champ est encore affiché jusqu'à la fin de cette image.
    WidgetsBinding.instance.addPostFrameCallback((_) => line.field.dispose());
  }

  Future<void> _add() async {
    final foods = await openFoodPicker(
      context,
      subtitle: 'Coche ceux à ajouter, puis règle les quantités.',
      present: {for (final l in _lines) l.item.foodId},
    );
    if (foods == null || !mounted) return;
    setState(() => _lines.addAll([for (final f in foods) _Line(newItem(f))]));
  }

  void _save(List<MealItem> items) => Navigator.pop<ItemsResult>(context, (
    items: items,
    name: widget.asksName ? _name.text.trim() : null,
    destination: _destination,
  ));

  String? get _problem {
    if (_lines.isEmpty) return 'Garde au moins un aliment.';
    if (_lines.any((l) => l.quantity <= 0)) {
      return widget.canChangeList
          ? 'Indique une quantité pour chaque aliment.'
          : 'Indique une quantité.';
    }
    if (widget.asksName && _name.text.trim().isEmpty) {
      return 'Donne un nom au plat.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final items = [for (final l in _lines) l.value];
    final nutrients = Nutrients(items);
    final problem = _problem;
    return SheetFrame(
      title: widget.title,
      subtitle: widget.subtitle,
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.asksName) ...[
              LabeledField(
                label: 'Nom du plat',
                controller: _name,
                capitalize: true,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
            ],
            for (final line in _lines) _row(line),
            if (widget.canChangeList)
              OutlinedButton(
                onPressed: _add,
                child: const Text('Ajouter des aliments'),
              ),
            if (_destination case final destination?)
              MealFields(
                value: destination,
                asksEaten: widget.asksEaten,
                onChanged: (d) => setState(() => _destination = d),
              ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${formatNumber(nutrients.kcal)} kcal',
                    style: display(26),
                  ),
                  const SizedBox(height: 6),
                  NutrientDetail(nutrients),
                  if (problem != null) ...[
                    const SizedBox(height: 10),
                    Semantics(
                      liveRegion: true,
                      child: Text(problem, style: body(14, weight: 700)),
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
          onPressed: problem != null ? null : () => _save(items),
          child: Text(_destination?.saveLabel ?? widget.saveLabel),
        ),
      ],
    );
  }

  Widget _row(_Line line) {
    final name = line.item.foodName;
    return Padding(
      key: ObjectKey(line),
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: Palette.blanc,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 2, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.canChangeList ? name : 'Quantité',
                      style: body(15, weight: 700),
                    ),
                    Text(
                      '${formatNumber(Nutrients([line.value]).kcal)} kcal',
                      style: body(13),
                    ),
                  ],
                ),
              ),
              _button(
                Icons.remove_rounded,
                'Moins de $name',
                () => _step(line, -1),
              ),
              SizedBox(
                width: 58,
                child: Column(
                  children: [
                    Semantics(
                      label: 'Quantité de $name',
                      child: TextField(
                        controller: line.field,
                        onChanged: (_) => setState(() {}),
                        textAlign: TextAlign.center,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [decimalInput],
                        style: body(16, weight: 700),
                        decoration: const InputDecoration(
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                    Text(unitLabel(line.item.unit), style: body(12)),
                  ],
                ),
              ),
              _button(Icons.add_rounded, 'Plus de $name', () => _step(line, 1)),
              if (widget.canChangeList)
                _button(
                  Icons.delete_outline_rounded,
                  'Enlever $name',
                  () => _remove(line),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _button(IconData icon, String tooltip, VoidCallback onPressed) =>
      IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        iconSize: 21,
        constraints: const BoxConstraints(minWidth: 42, minHeight: 44),
        padding: EdgeInsets.zero,
        icon: Icon(icon),
      );
}
