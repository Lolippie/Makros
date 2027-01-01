import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

/// Texte de 20 px de haut ; 10 px par caractère.
LabelText at(String text, double x, double y) => LabelText(
  text,
  left: x,
  top: y,
  right: x + text.length * 10,
  bottom: y + 20,
);

void main() {
  test('tableau à deux colonnes : celle pour 100 g, même en second', () {
    final label = readNutritionLabel([
      at('Par portion 30 g', 300, 0),
      at('Pour 100 g', 520, 2),
      at('Énergie', 0, 40),
      at('676 kJ / 162 kcal', 300, 41),
      at('2252 kJ / 539 kcal', 520, 39),
      at('Matières grasses', 0, 80),
      at('9,3 g', 300, 82),
      at('30,9 g', 520, 78),
      at('dont acides gras saturés', 0, 120),
      at('3,2 g', 300, 120),
      at('10,6 g', 520, 121),
      at('Glucides', 0, 160),
      at('17,3 g', 300, 160),
      at('57,5 g', 520, 160),
      at('dont sucres', 0, 200),
      at('16,9 g', 300, 200),
      at('56,3 g', 520, 200),
      at('Protéines', 0, 240),
      at('1,9 g', 300, 240),
      at('6,3 g', 520, 240),
      at('Sel', 0, 280),
      at('0,032 g', 300, 280),
      at('0,107 g', 520, 280),
    ]);
    expect(label.basis, NutritionBasis.per100g);
    expect(label.values, {
      LabelNutrient.calories: 539,
      LabelNutrient.fat: 30.9,
      LabelNutrient.saturatedFat: 10.6,
      LabelNutrient.carbohydrates: 57.5,
      LabelNutrient.sugars: 56.3,
      LabelNutrient.protein: 6.3,
      LabelNutrient.salt: .107,
    });
  });

  test('libellé et valeur dans un seul texte, boisson, kcal à la ligne', () {
    final label = readNutritionLabel([
      at('Valeurs pour 100 ml', 0, 0),
      at('Energie 180 kJ', 0, 40),
      at('42 kcal', 80, 80),
      at('Lipides 0 g 0%', 0, 120),
      at('Glucides 10,6 g 4 %', 0, 160),
      at('dont sucres 10,6 g 12 %', 0, 200),
      at('Sodium 5 mg', 0, 240),
    ]);
    expect(label.basis, NutritionBasis.per100ml);
    expect(label.values, {
      LabelNutrient.calories: 42,
      LabelNutrient.fat: 0,
      LabelNutrient.carbohydrates: 10.6,
      LabelNutrient.sugars: 10.6,
    });
  });

  test('libellé sur deux lignes', () {
    final label = readNutritionLabel([
      at('dont acides gras saturés', 0, 0),
      at('1,2 g', 300, 24),
      at('Glucides', 0, 80),
      at('4 g', 300, 80),
    ]);
    expect(label.values, {
      LabelNutrient.saturatedFat: 1.2,
      LabelNutrient.carbohydrates: 4,
    });
  });

  test('« g » lu 9, « 0 » lu O, traces et valeurs douteuses', () {
    final label = readNutritionLabel([
      at('Lipides 0,59', 0, 0),
      at('Glucides 119', 0, 40),
      at('Protéines O,5 g', 0, 80),
      at('Sel <0,01 g', 0, 120),
      at('Fibres 250 g', 0, 160),
    ]);
    expect(label.values, {
      LabelNutrient.fat: .5,
      LabelNutrient.protein: .5,
      LabelNutrient.salt: .01,
    });
    expect(label.basis, isNull);
  });

  test('rien de lisible', () {
    expect(readNutritionLabel(const []).values, isEmpty);
    expect(readNutritionLabel([at('Skyr nature', 0, 0)]).values, isEmpty);
  });

  test('macros plus énergétiques que les calories annoncées', () {
    Macros m(double kcal, double p, double c, double f) =>
        Macros(calories: kcal, protein: p, carbohydrates: c, fat: f);
    expect(m(3, 3.5, 80, 14).exceedsCalories, isTrue);
    expect(m(539, 6.3, 57.5, 30.9).exceedsCalories, isFalse);
    // Vin : l'alcool compte dans les calories, pas dans les macros.
    expect(m(85, .1, 2.6, 0).exceedsCalories, isFalse);
  });
}
