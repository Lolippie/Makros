import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';

import 'support.dart';

void main() {
  Future<void> tapOn(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('premier lancement : tout est vide, rien d’inventé', (
    tester,
  ) async {
    await startApp(tester, filled: false);
    expect(find.text('kcal, sans objectif pour aujourd’hui'), findsOneWidget);
    expect(find.text('Ajouter'), findsNWidgets(4));
    expect(find.text('0 sur 4'), findsOneWidget);
  });

  testWidgets('la carte des calories se retourne', (tester) async {
    await startApp(tester);
    expect(find.text('sur 2\u00a0150 kcal, reste 1\u00a0485'), findsOneWidget);
    await tapOn(tester, find.text('Voir le détail'));
    expect(find.text('Par kilo de poids'), findsOneWidget);
    // La pomme n'a pas de fibres connues : la somme est un minimum.
    expect(find.text('min. 2 g / 30 g'), findsOneWidget);
    await tapOn(tester, find.text('Revenir à l’essentiel'));
    expect(find.text('Calories mangées'), findsOneWidget);
  });

  testWidgets('supprimer un aliment puis annuler', (tester) async {
    await startApp(tester);
    await tapOn(tester, find.text('Skyr'));
    await tapOn(tester, find.byTooltip('Supprimer Skyr'));
    expect(find.text('Skyr'), findsNothing);
    expect(find.text('Pomme'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.text('Skyr'), findsOneWidget);
  });

  testWidgets('modifier un plat du jour ne touche pas le plat enregistré', (
    tester,
  ) async {
    final db = await startApp(tester);
    await tapOn(tester, find.text('Poulet riz'));
    await tapOn(tester, find.byTooltip('Modifier le plat : Poulet riz'));
    await tapOn(tester, find.byTooltip('Enlever Riz cuit'));
    await tester.enterText(find.byType(TextField), '250');
    await tester.pumpAndSettle();
    await tapOn(tester, find.text('Enregistrer'));
    await tapOn(tester, find.byTooltip('Fermer le détail : Poulet riz'));
    expect(find.text('Plat, 1 aliment, modifié'), findsOneWidget);

    final meal = (await MealRepository(
      db,
    ).mealsOn(user, today)).firstWhere((m) => m.id == 'm1');
    expect(meal.items.single.quantity, 250);
    final saved = await RecipeRepository(db).recipe('r1');
    expect(saved!.ingredients.map((i) => i.quantity), [130, 200]);
  });

  testWidgets('une quantité vide bloque l’enregistrement', (tester) async {
    await startApp(tester);
    await tapOn(tester, find.text('Skyr'));
    await tapOn(tester, find.byTooltip('Modifier la quantité : Skyr'));
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(find.text('Indique une quantité.'), findsOneWidget);
    final save = find.widgetWithText(FilledButton, 'Enregistrer');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
  });

  testWidgets('ajout rapide ouvert : rien ne réagit derrière', (tester) async {
    await startApp(tester);
    await tester.tap(find.byTooltip('Ajouter à ma journée'));
    await tester.pumpAndSettle();
    expect(find.text('Scanner'), findsOneWidget);
    // Touche là où se trouve « Voir le détail » : ferme sans retourner.
    await tester.tap(find.text('Voir le détail'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Scanner'), findsNothing);
    expect(find.text('Calories mangées'), findsOneWidget);
  });

  testWidgets('« Ajouter » d’un repas vide y ajoute les aliments cochés', (
    tester,
  ) async {
    final db = await startApp(tester);
    await tapOn(tester, find.text('Ajouter').last);
    await tapOn(tester, find.text('Aliment'));
    await tapOn(tester, find.text('Pomme').last);
    await tapOn(tester, find.text('Flocons d’avoine').last);
    await tapOn(tester, find.text('Ajouter (2)'));
    await tapOn(tester, find.widgetWithText(FilledButton, 'Ajouter').last);
    final meals = await MealRepository(db).mealsOn(user, today);
    final dinner = meals.singleWhere((m) => m.type == MealType.dinner);
    expect(dinner.items.map((i) => i.foodName), ['Pomme', 'Flocons d’avoine']);
    expect(find.text('2 aliments ajoutés'), findsOneWidget);
  });

  testWidgets('ajoute un plat enregistré au repas choisi', (tester) async {
    final db = await startApp(tester);
    await tapOn(tester, find.byTooltip('Ajouter à ma journée'));
    await tapOn(tester, find.text('Plat'));
    await tapOn(tester, find.text('Dîner').last);
    await tapOn(tester, find.text('Porridge'));
    final meals = await MealRepository(db).mealsOn(user, today);
    final dinner = meals.singleWhere((m) => m.type == MealType.dinner);
    expect(dinner.recipeId, 'r2');
  });

  testWidgets('petit écran et texte agrandi : rien ne déborde', (tester) async {
    await startApp(tester, textScale: 1.8, size: const Size(340, 720));
    await tapOn(tester, find.text('Poulet riz'));
    await tapOn(tester, find.byTooltip('Modifier le plat : Poulet riz'));
    expect(tester.takeException(), isNull);
  });
}
