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
    expect(find.text('kcal notées'), findsOneWidget);
    expect(find.text('Ajouter un élément'), findsNWidgets(4));
    expect(find.text('Rien de noté.'), findsNWidgets(4));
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

  testWidgets('depuis un repas vide : les aliments cochés y vont directement', (
    tester,
  ) async {
    final db = await startApp(tester);
    await tapOn(tester, find.text('Ajouter un élément').last);
    await tapOn(tester, find.text('Aliment'));
    // Les récents d'abord, avec la dernière quantité.
    expect(find.text('La dernière fois : 150 g'), findsOneWidget);
    await tapOn(tester, find.text('Pomme').last);
    await tapOn(tester, find.text('Tous'));
    await tapOn(tester, find.text('Flocons d’avoine').last);
    await tapOn(tester, find.text('Continuer (2)'));
    await tapOn(tester, find.widgetWithText(FilledButton, 'Ajouter').last);
    final meals = await MealRepository(db).mealsOn(user, today);
    final dinner = meals.singleWhere((m) => m.type == MealType.dinner);
    expect(dinner.items.map((i) => (i.foodName, i.quantity)), [
      ('Pomme', 150),
      ('Flocons d’avoine', 100),
    ]);
    expect(find.text('2 aliments ajoutés au dîner'), findsOneWidget);
  });

  testWidgets('le bouton est le même sur un repas vide ou rempli', (
    tester,
  ) async {
    final db = await startApp(tester);
    expect(find.text('Ajouter un élément'), findsNWidgets(4));
    await tapOn(tester, find.text('Ajouter un élément').at(1));
    await tapOn(tester, find.text('Plat'));
    // Trouvé par un de ses aliments.
    await tester.enterText(find.byType(TextField), 'avoine');
    await tester.pumpAndSettle();
    expect(find.text('Poulet, Riz cuit'), findsNothing);
    await tapOn(tester, find.text('Porridge'));
    await tapOn(tester, find.widgetWithText(FilledButton, 'Ajouter').last);
    expect(find.text('Plat ajouté au déjeuner'), findsOneWidget);
    final meals = await MealRepository(db).mealsOn(user, today);
    expect(meals.singleWhere((m) => m.recipeId == 'r2').type, MealType.lunch);
  });

  testWidgets('plat depuis le + : portions et repas, puis ajout', (
    tester,
  ) async {
    final db = await startApp(tester);
    final repository = MealRepository(db);
    final before = (await repository.mealsOn(user, today)).length;
    await tapOn(tester, find.byTooltip('Ajouter à ma journée'));
    await tapOn(tester, find.text('Plat'));
    await tapOn(tester, find.text('Porridge'));
    expect(find.text('Portions'), findsOneWidget);
    expect((await repository.mealsOn(user, today)).length, before);

    // Retour : on retrouve la liste des plats.
    await tapOn(tester, find.text('Retour').last);
    expect(find.text('Portions'), findsNothing);
    await tapOn(tester, find.text('Porridge'));
    await tapOn(tester, find.byTooltip('Plus de portions'));
    await tapOn(tester, find.text('Petit-déjeuner').last);
    await tapOn(tester, find.widgetWithText(FilledButton, 'Ajouter').last);
    final meals = await repository.mealsOn(user, today);
    final porridge = meals.singleWhere((m) => m.recipeId == 'r2');
    expect(porridge.type, MealType.breakfast);
    expect(porridge.items.single.quantity, 90);
  });

  testWidgets('aliments depuis le + : quantités et repas', (tester) async {
    final db = await startApp(tester);
    await tapOn(tester, find.byTooltip('Ajouter à ma journée'));
    await tapOn(tester, find.text('Aliment'));
    // Chercher passe sur tous les aliments.
    await tester.enterText(find.byType(TextField), 'flocons');
    await tester.pumpAndSettle();
    await tapOn(tester, find.text('Flocons d’avoine').last);
    await tapOn(tester, find.text('Continuer (1)'));
    await tester.enterText(find.byType(TextField).last, '60');
    await tester.pumpAndSettle();
    await tapOn(tester, find.text('Collation').last);
    await tapOn(tester, find.widgetWithText(FilledButton, 'Ajouter').last);
    expect(find.text('Aliment ajouté à la collation'), findsOneWidget);
    final meals = await MealRepository(db).mealsOn(user, today);
    final item = meals
        .where((m) => m.type == MealType.snack)
        .expand((m) => m.items)
        .singleWhere((i) => i.foodName == 'Flocons d’avoine');
    expect(item.quantity, 60);
  });

  testWidgets('petit écran et texte agrandi : rien ne déborde', (tester) async {
    await startApp(tester, textScale: 1.8, size: const Size(340, 720));
    await tapOn(tester, find.byTooltip('Ajouter à ma journée'));
    await tapOn(tester, find.text('Plat'));
    await tapOn(tester, find.text('Porridge'));
    expect(tester.takeException(), isNull);
    await tapOn(tester, find.text('Retour').last);
    await tapOn(tester, find.text('Retour').last);
    await tapOn(tester, find.text('Poulet riz'));
    await tapOn(tester, find.byTooltip('Modifier le plat : Poulet riz'));
    expect(tester.takeException(), isNull);
  });
}
