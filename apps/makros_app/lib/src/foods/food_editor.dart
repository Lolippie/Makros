import 'package:flutter/material.dart';
import 'package:makros_models/models.dart';

import '../data/app_storage.dart';
import '../text.dart';
import '../widgets/fields.dart';
import '../widgets/sheet.dart';

/// Crée un aliment ; rend la fiche, sans l'enregistrer.
Future<Food?> openFoodEditor(BuildContext context, {String name = ''}) =>
    openSheet<Food>(context, FoodEditor(initialName: name));

class FoodEditor extends StatefulWidget {
  const FoodEditor({super.key, this.initialName = ''});

  final String initialName;

  @override
  State<FoodEditor> createState() => _FoodEditorState();
}

class _FoodEditorState extends State<FoodEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initialName);
  final _values = {for (final f in _Field.values) f: TextEditingController()};
  var _basis = NutritionBasis.per100g;

  @override
  void dispose() {
    _name.dispose();
    for (final c in _values.values) {
      c.dispose();
    }
    super.dispose();
  }

  double? _value(_Field field) => parseNumber(_values[field]!.text);

  String? _check(_Field field) {
    final text = _values[field]!.text.trim();
    if (text.isEmpty) return field.required ? 'À remplir' : null;
    final value = _value(field);
    if (value == null) return 'Nombre attendu';
    if (field == _Field.kcal) {
      return value > 900 ? '900 kcal au plus' : null;
    }
    if (value > 100 && _basis == NutritionBasis.per100g) return '100 g au plus';
    final parent = switch (field) {
      _Field.sugars => (_Field.carbs, 'Plus que les glucides'),
      _Field.saturated => (_Field.fat, 'Plus que les lipides'),
      _ => null,
    };
    final limit = parent == null ? null : _value(parent.$1);
    return limit != null && value > limit ? parent!.$2 : null;
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final sugars = _value(_Field.sugars);
    final saturated = _value(_Field.saturated);
    final salt = _value(_Field.salt);
    Navigator.pop(
      context,
      Food(
        id: newUuid(),
        name: _name.text.trim(),
        nutritionBasis: _basis,
        macros: Macros(
          calories: _value(_Field.kcal)!,
          protein: _value(_Field.protein)!,
          carbohydrates: _value(_Field.carbs)!,
          fat: _value(_Field.fat)!,
          fiber: _value(_Field.fiber),
        ),
        secondaryNutrients: sugars == null && saturated == null && salt == null
            ? null
            : SecondaryNutrients(
                sugars: sugars,
                saturatedFat: saturated,
                salt: salt,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: 'Créer un aliment',
    subtitle:
        'Recopie les valeurs de l’étiquette. Les champs facultatifs '
        'peuvent rester vides.',
    tall: true,
    content: Form(
      key: _form,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LabeledField(
              label: 'Nom',
              controller: _name,
              capitalize: true,
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Donne un nom à l’aliment' : null,
            ),
            const SizedBox(height: 14),
            PillTabs(
              labels: const ['Pour 100 g', 'Pour 100 ml'],
              selected: _basis.index,
              onSelected: (i) =>
                  setState(() => _basis = NutritionBasis.values[i]),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < _Field.values.length; i += 2) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (j, field)
                      in _Field.values.skip(i).take(2).indexed) ...[
                    if (j > 0) const SizedBox(width: 10),
                    Expanded(
                      child: LabeledField(
                        label: field == _Field.kcal
                            ? 'Calories (kcal)'
                            : '${field.label} (g)',
                        controller: _values[field],
                        decimal: true,
                        validator: (_) => _check(field),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    ),
    actions: [
      OutlinedButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annuler'),
      ),
      FilledButton(onPressed: _save, child: const Text('Enregistrer')),
    ],
  );
}

enum _Field {
  kcal('Calories', required: true),
  protein('Protéines', required: true),
  carbs('Glucides', required: true),
  sugars('Sucres'),
  fat('Lipides', required: true),
  saturated('Graisses saturées'),
  fiber('Fibres'),
  salt('Sel');

  const _Field(this.label, {this.required = false});

  final String label;
  final bool required;
}
