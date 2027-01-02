import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import '../data/app_storage.dart';
import '../text.dart';
import '../theme.dart';
import '../widgets/fields.dart';
import '../widgets/sheet.dart';
import 'food_sources.dart';

/// Crée un aliment ; rend la fiche, sans l'enregistrer.
Future<Food?> openFoodEditor(BuildContext context, {String name = ''}) =>
    openSheet<Food>(context, FoodEditor(draft: FoodDraft(name: name)));

/// Ce qui est déjà connu d'un aliment à créer ou à compléter.
class FoodDraft {
  const FoodDraft({
    this.name = '',
    this.barcode,
    this.imageUrl,
    this.servingSize,
    this.category,
    this.basis = NutritionBasis.per100g,
    this.values = const {},
  });

  factory FoodDraft.fromFood(Food food) => FoodDraft(
    name: food.name,
    barcode: food.barcode,
    imageUrl: food.imageUrl,
    servingSize: food.servingSize,
    category: food.foodCategory,
    basis: food.nutritionBasis,
    values: {
      LabelNutrient.calories: food.macros.calories,
      LabelNutrient.fat: food.macros.fat,
      LabelNutrient.saturatedFat: ?food.secondaryNutrients?.saturatedFat,
      LabelNutrient.carbohydrates: food.macros.carbohydrates,
      LabelNutrient.sugars: ?food.secondaryNutrients?.sugars,
      LabelNutrient.fiber: ?food.macros.fiber,
      LabelNutrient.protein: food.macros.protein,
      LabelNutrient.salt: ?food.secondaryNutrients?.salt,
    },
  );

  factory FoodDraft.fromProduct(OffProduct product) => FoodDraft(
    name: product.displayName ?? '',
    barcode: product.barcode,
    imageUrl: product.imageUrl,
    servingSize: product.servingSize,
    basis: product.nutritionBasis,
    values: {
      LabelNutrient.calories: ?product.calories,
      LabelNutrient.fat: ?product.fat,
      LabelNutrient.saturatedFat: ?product.saturatedFat,
      LabelNutrient.carbohydrates: ?product.carbohydrates,
      LabelNutrient.sugars: ?product.sugars,
      LabelNutrient.fiber: ?product.fiber,
      LabelNutrient.protein: ?product.protein,
      LabelNutrient.salt: ?product.salt,
    },
  );

  final String name;
  final String? barcode;
  final String? imageUrl;
  final double? servingSize;
  final FoodCategory? category;
  final NutritionBasis basis;
  final Map<LabelNutrient, double> values;
}

class FoodEditor extends ConsumerStatefulWidget {
  const FoodEditor({
    super.key,
    this.id,
    this.draft = const FoodDraft(),
    this.title,
    this.subtitle,
  });

  /// Aliment à corriger ; null pour en créer un.
  final String? id;
  final FoodDraft draft;
  final String? title;
  final String? subtitle;

  @override
  ConsumerState<FoodEditor> createState() => _FoodEditorState();
}

/// Ordre de l'étiquette européenne.
const _fields = {
  LabelNutrient.calories: ('Énergie', 'kcal'),
  LabelNutrient.fat: ('Matières grasses', 'g'),
  LabelNutrient.saturatedFat: ('dont acides gras saturés', 'g'),
  LabelNutrient.carbohydrates: ('Glucides', 'g'),
  LabelNutrient.sugars: ('dont sucres', 'g'),
  LabelNutrient.fiber: ('Fibres', 'g'),
  LabelNutrient.protein: ('Protéines', 'g'),
  LabelNutrient.salt: ('Sel', 'g'),
};
const _required = {
  LabelNutrient.calories,
  LabelNutrient.fat,
  LabelNutrient.carbohydrates,
  LabelNutrient.protein,
};

class _FoodEditorState extends ConsumerState<FoodEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.draft.name);
  late final _values = {
    for (final n in _fields.keys)
      n: TextEditingController(text: _text(widget.draft.values[n])),
  };
  late var _basis = widget.draft.basis;

  /// Valeurs venues de la photo et pas encore retouchées.
  final _read = <LabelNutrient>{};
  var _reading = false;
  String? _photoMessage;

  @override
  void dispose() {
    _name.dispose();
    for (final c in _values.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Deux décimales : le sel se joue au centième.
  static String _text(double? value) => value == null
      ? ''
      : value
            .toStringAsFixed(2)
            .replaceFirst(RegExp(r'\.?0+$'), '')
            .replaceFirst('.', ',');

  double? _value(LabelNutrient n) => parseNumber(_values[n]!.text);

  Macros? get _macros {
    final kcal = _value(LabelNutrient.calories);
    final protein = _value(LabelNutrient.protein);
    final carbs = _value(LabelNutrient.carbohydrates);
    final fat = _value(LabelNutrient.fat);
    if (kcal == null || protein == null || carbs == null || fat == null) {
      return null;
    }
    return Macros(
      calories: kcal,
      protein: protein,
      carbohydrates: carbs,
      fat: fat,
      fiber: _value(LabelNutrient.fiber),
    );
  }

  String? _check(LabelNutrient n) {
    final text = _values[n]!.text.trim();
    if (text.isEmpty) return _required.contains(n) ? 'À remplir' : null;
    final value = _value(n);
    if (value == null) return 'Nombre attendu';
    if (n == LabelNutrient.calories) {
      return value > 900 ? '900 kcal au plus' : null;
    }
    if (value > 100 && _basis == NutritionBasis.per100g) return '100 g au plus';
    final parent = switch (n) {
      LabelNutrient.sugars => (
        LabelNutrient.carbohydrates,
        'Plus que les glucides',
      ),
      LabelNutrient.saturatedFat => (
        LabelNutrient.fat,
        'Plus que les matières grasses',
      ),
      _ => null,
    };
    final limit = parent == null ? null : _value(parent.$1);
    return limit != null && value > limit ? parent!.$2 : null;
  }

  Future<void> _photograph(
    Future<List<LabelText>?> Function() photograph,
  ) async {
    setState(() {
      _reading = true;
      _photoMessage = null;
    });
    String? message;
    try {
      final texts = await photograph();
      if (!mounted) return;
      if (texts != null) message = _fill(readNutritionLabel(texts));
    } on PlatformException catch (error) {
      message = error.code.contains('denied')
          ? 'Makros n’a pas accès à la caméra. Autorise-la dans les réglages '
                'du téléphone.'
          : 'La photo n’a pas marché. Réessaie, ou recopie les valeurs.';
    }
    if (!mounted) return;
    setState(() {
      _reading = false;
      _photoMessage = message;
    });
  }

  String _fill(NutritionLabel label) {
    if (label.values.isEmpty) {
      return 'Je n’ai rien pu lire. Reprends la photo bien à plat et de près, '
          'ou recopie les valeurs.';
    }
    _read
      ..clear()
      ..addAll(label.values.keys);
    label.values.forEach((n, value) => _values[n]!.text = _text(value));
    _basis = label.basis ?? _basis;
    return 'Lu sur ta photo. Compare chaque valeur en lilas avec la colonne '
        '« pour 100 ${unitLabel(_basis.unit)} ».';
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final sugars = _value(LabelNutrient.sugars);
    final saturated = _value(LabelNutrient.saturatedFat);
    final salt = _value(LabelNutrient.salt);
    Navigator.pop(
      context,
      Food(
        id: widget.id ?? newUuid(),
        name: _name.text.trim(),
        barcode: widget.draft.barcode,
        imageUrl: widget.draft.imageUrl,
        servingSize: widget.draft.servingSize,
        foodCategory: widget.draft.category,
        nutritionBasis: _basis,
        macros: _macros!,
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
  Widget build(BuildContext context) {
    final photograph = ref.watch(labelPhotoProvider);
    return SheetFrame(
      title: widget.title ?? 'Créer un aliment',
      subtitle:
          widget.subtitle ??
          'Recopie les valeurs de l’étiquette. Saturés, sucres, fibres et sel '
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
                validator: (v) => (v ?? '').trim().isEmpty
                    ? 'Donne un nom à l’aliment'
                    : null,
              ),
              const SizedBox(height: 14),
              if (photograph != null) ...[
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Palette.sauge,
                    foregroundColor: Palette.encre,
                  ),
                  onPressed: _reading ? null : () => _photograph(photograph),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(
                    _reading ? 'Lecture en cours' : 'Photographier le tableau',
                  ),
                ),
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _photoMessage ??
                        'La photo est lue sur ton téléphone, puis effacée.',
                    style: body(13, weight: _photoMessage == null ? 400 : 700),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              PillTabs(
                labels: const ['Pour 100 g', 'Pour 100 ml'],
                selected: _basis.index,
                onSelected: (i) =>
                    setState(() => _basis = NutritionBasis.values[i]),
              ),
              const SizedBox(height: 14),
              for (final n in _fields.keys) _row(n),
              if (_macros?.exceedsCalories ?? false)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      'Les calories semblent trop basses pour ces macros : '
                      'vérifie les valeurs.',
                      style: body(14, weight: 700),
                    ),
                  ),
                ),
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

  Widget _row(LabelNutrient n) {
    final (label, unit) = _fields[n]!;
    final sub = label.startsWith('dont');
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: Palette.blanc,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: EdgeInsets.fromLTRB(sub ? 30 : 16, 8, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: ExcludeSemantics(
                  child: Text(label, style: body(15, weight: sub ? 500 : 700)),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 104,
                child: Semantics(
                  label: '$label ($unit)',
                  child: TextFormField(
                    controller: _values[n],
                    onChanged: (_) => setState(() => _read.remove(n)),
                    validator: (_) => _check(n),
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.next,
                    inputFormatters: [decimalInput],
                    style: body(16, weight: 700),
                    decoration: InputDecoration(
                      isDense: true,
                      fillColor: _read.contains(n) ? Palette.lilas : null,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 12,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ExcludeSemantics(child: Text(unit, style: body(14, weight: 600))),
            ],
          ),
        ),
      ),
    );
  }
}
