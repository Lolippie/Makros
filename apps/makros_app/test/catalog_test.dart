import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makros_app/src/data/app_storage.dart';
import 'package:makros_app/src/text.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';

import 'support.dart';

void main() {
  Future<void> open(WidgetTester tester, String section) async {
    await tester.tap(find.byTooltip('Ouvrir le menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(section).last);
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.descendant(
    of: find.bySemanticsLabel(label),
    matching: find.byType(EditableText),
  );

  testWidgets('Plats : recherche sans accents, suppression annulable', (
    tester,
  ) async {
    final db = await startApp(tester);
    await open(tester, 'Plats');
    expect(find.text('Porridge'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'POULÉT');
    await tester.pumpAndSettle();
    expect(find.text('Porridge'), findsNothing);
    await tester.tap(find.byTooltip('Actions pour Poulet riz'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    expect(await RecipeRepository(db).recipe('r1'), isNull);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    final back = await RecipeRepository(db).recipe('r1');
    expect(back!.ingredients, hasLength(2));
  });

  testWidgets('Aliments : retirer un favori garde l’aliment', (tester) async {
    await startApp(tester);
    await open(tester, 'Aliments');
    await tester.tap(find.text('Favoris'));
    await tester.pumpAndSettle();
    expect(find.text('Skyr'), findsOneWidget);
    await tester.tap(find.byTooltip('Actions pour Skyr'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retirer'));
    await tester.pumpAndSettle();
    expect(find.text('Skyr'), findsNothing);
    await tester.tap(find.text('Aliments').last);
    await tester.pumpAndSettle();
    expect(find.text('Skyr'), findsOneWidget);
  });

  testWidgets('Aliments : supprimer un favori est entièrement annulable', (
    tester,
  ) async {
    final db = await startApp(tester);
    await open(tester, 'Aliments');
    await tester.tap(find.byTooltip('Actions pour Skyr'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    expect(find.text('Skyr'), findsNothing);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.text('Skyr'), findsOneWidget);
    expect(await FavoriteRepository(db).foods(user), hasLength(1));
  });

  testWidgets('modifier un aliment : les plats suivent, pas le journal', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final db = await startApp(tester);
    await open(tester, 'Aliments');
    await tester.tap(find.text('Poulet'));
    await tester.pumpAndSettle();
    expect(find.text('Modifier l’aliment'), findsOneWidget);
    await tester.enterText(field('Énergie (kcal)'), '200');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('200 kcal pour 100 g'), findsOneWidget);
    double kcal(Iterable<MealItem> items) =>
        items.singleWhere((i) => i.foodId == 'Poulet').macrosPer100.calories;
    final recipes = RecipeRepository(db);
    expect(kcal((await recipes.recipe('r1'))!.ingredients), 200);
    final meals = await MealRepository(db).mealsOn(user, today);
    expect(kcal(meals.expand((m) => m.items)), 158);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(kcal((await recipes.recipe('r1'))!.ingredients), 158);
    handle.dispose();
  });

  testWidgets('modifier un plat enregistré garde les repas mangés', (
    tester,
  ) async {
    final db = await startApp(tester);
    await open(tester, 'Plats');
    await tester.tap(find.byTooltip('Actions pour Poulet riz'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modifier'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), 'Poulet seul');
    await tester.tap(find.byTooltip('Enlever Riz cuit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    final saved = await RecipeRepository(db).recipe('r1');
    expect(saved!.name, 'Poulet seul');
    expect(saved.ingredients, hasLength(1));
    final meals = await MealRepository(db).mealsOn(user, today);
    expect(meals.firstWhere((m) => m.id == 'm1').items, hasLength(2));
  });

  testWidgets('créer un aliment : vérifie puis enregistre', (tester) async {
    final handle = tester.ensureSemantics();
    final db = await startApp(tester, filled: false);
    await open(tester, 'Aliments');
    await tester.tap(find.text('Ajouter un aliment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Créer à la main'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('Donne un nom à l’aliment'), findsOneWidget);
    expect(find.text('À remplir'), findsNWidgets(4));

    for (final (label, value) in [
      ('Nom', 'Amandes'),
      ('Énergie (kcal)', '610'),
      ('Protéines (g)', '21'),
      ('Glucides (g)', '9,5'),
      ('dont sucres (g)', '12'),
      ('Matières grasses (g)', '52'),
    ]) {
      await tester.enterText(field(label), value);
    }
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('Plus que les glucides'), findsOneWidget);
    await tester.enterText(field('dont sucres (g)'), '');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    final saved = (await FoodRepository(db).foods(user)).single;
    expect(saved.macros.carbohydrates, 9.5);
    expect(saved.macros.fiber, isNull);
    expect(saved.secondaryNutrients, isNull);
    handle.dispose();
  });

  testWidgets('le retour ramène à « Mes repas »', (tester) async {
    await startApp(tester);
    await open(tester, 'Courses');
    expect(find.text('Aucune liste'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Voir la semaine'), findsOneWidget);
  });

  test('nombres, saisie et identifiants', () {
    expect(formatNumber(1331), '1\u00a0331');
    expect(formatNumber(1234567), '1\u00a0234\u00a0567');
    expect(formatNumber(9.97), '10');
    expect(formatNumber(6.4), '6,4');
    expect(formatNumber(3), '3');
    expect(parseNumber('9,5'), 9.5);
    expect(parseNumber('1,2,3'), isNull);
    expect(
      newUuid(),
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
  });
}
