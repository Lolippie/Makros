import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makros_app/src/planning/availability.dart';
import 'package:makros_app/src/text.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';

import 'support.dart';

PantryItem stock(Food f, [double? quantity]) => PantryItem.fromFood(
  userId: user,
  food: f,
  availableQuantity: quantity,
  now: now,
);

PlannedMeal planned(
  String id, {
  String? recipeId,
  double servings = 1,
  List<MealItem> items = const [],
  MealType type = MealType.dinner,
  DateTime? date,
}) => PlannedMeal(
  id: id,
  userId: user,
  date: date ?? today,
  type: type,
  name: recipeId,
  recipeId: recipeId,
  recipeServings: recipeId == null ? null : servings,
  items: items,
  createdAt: now,
  updatedAt: now,
);

void main() {
  Future<void> tapOn(WidgetTester tester, Finder finder) async {
    // Au milieu : ni sous le bouton fixe, ni sous le message.
    await Scrollable.ensureVisible(tester.element(finder), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> go(WidgetTester tester, String section) async {
    await tester.ensureVisible(find.byTooltip('Ouvrir le menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ouvrir le menu'));
    await tester.pumpAndSettle();
    await tapOn(tester, find.text(section).last);
  }

  /// Bouton fixe du bas : toujours visible, rien à faire défiler.
  Future<void> press(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(FilledButton, label).last);
    await tester.pumpAndSettle();
  }

  Future<void> shop(WidgetTester tester) async {
    await go(tester, 'Mes repas');
    await tapOn(tester, find.byTooltip('Voir la semaine'));
    await press(tester, 'Préparer mes courses');
  }

  group('aliments manquants', () {
    final dish = recipe('r', 'Plat', [item(chicken, 130), item(rice, 200)]);

    test('absent, insuffisant, sans quantité', () {
      expect(missingFor(dish, []), ['Poulet', 'Riz cuit']);
      expect(missingFor(dish, [stock(chicken, 100), stock(rice)]), ['Poulet']);
      expect(missingFor(dish, [stock(chicken, 130), stock(rice)]), isEmpty);
    });

    test('plats faisables : complets d’abord, à un aliment près', () {
      final porridge = recipe('p', 'Porridge', [item(oats, 60)]);
      List<String> names(List<PantryItem> pantry) => [
        for (final c in cookableRecipes([dish, porridge], pantry))
          c.recipe.name,
      ];
      expect(names([]), isEmpty);
      expect(names([stock(rice)]), ['Plat']);
      expect(names([stock(rice), stock(oats)]), ['Porridge', 'Plat']);
    });
  });

  test('périodes en toutes lettres', () {
    expect(
      periodLabel(DateTime.utc(2027, 1, 4), DateTime.utc(2027, 1, 10)),
      'Du 4 au 10 janvier',
    );
    expect(
      periodLabel(DateTime.utc(2027, 1, 28), DateTime.utc(2027, 2, 3)),
      'Du 28 janvier au 3 février',
    );
    final day = DateTime.utc(2027, 1, 4);
    expect(periodLabel(day, day), 'Le 4 janvier');
    expect(dayLabel(day), 'Lundi 4');
  });

  testWidgets('prévoir un plat, le manger, annuler', (tester) async {
    final db = await startApp(tester);
    final plans = PlannedMealRepository(db);
    final meals = MealRepository(db);
    final before = (await meals.mealsOn(user, today)).length;
    await tapOn(tester, find.text('Ajouter un élément').last);
    await tapOn(tester, find.text('Plat'));
    await tapOn(tester, find.text('Porridge'));
    await tapOn(tester, find.byTooltip('Plus de portions'));
    await tapOn(tester, find.text('Déjà mangé'));
    await press(tester, 'Prévoir');

    final plan = (await plans.plansOn(user, today)).single;
    expect(plan.type, MealType.dinner);
    expect(plan.recipeServings, 1.5);
    expect(find.text('Prévu, 1,5 portion, 342 kcal'), findsOneWidget);
    expect(find.text('342 kcal encore prévues'), findsOneWidget);
    // Un plan n'est ni mangé ni compté.
    expect((await meals.mealsOn(user, today)).length, before);
    expect(find.text('665'), findsOneWidget);

    // Le message disparaît seul.
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    final scroll = Scrollable.of(tester.element(find.text('Mangé'))).position;
    await Scrollable.ensureVisible(
      tester.element(find.text('Mangé')),
      alignment: .5,
    );
    await tester.pumpAndSettle();
    final position = scroll.pixels;
    expect(position, greaterThan(0));
    await tester.tap(find.text('Mangé'));
    await tester.pumpAndSettle();
    // L'écran ne remonte pas (le contenu raccourcit un peu), et
    // le plat n'apparaît qu'une fois.
    expect(scroll.pixels, closeTo(position, 60));
    expect(find.text('Porridge'), findsOneWidget);
    expect(find.text('1\u00a0007'), findsOneWidget);
    final eaten = (await meals.mealsOn(
      user,
      today,
    )).singleWhere((m) => m.type == MealType.dinner);
    expect(eaten.items.single.quantity, 90);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(scroll.pixels, closeTo(position, 60));
    expect((await meals.mealsOn(user, today)).length, before);
    expect((await plans.plansOn(user, today)).single.isEaten, isFalse);
  });

  testWidgets('demain : tout ajout est prévu, puis supprimé', (tester) async {
    final db = await startApp(tester);
    final plans = PlannedMealRepository(db);
    final tomorrow = today.add(const Duration(days: 1));
    await tester.fling(find.text('Petit-déjeuner'), const Offset(-300, 0), 900);
    await tester.pumpAndSettle();
    expect(find.text('Demain'), findsOneWidget);
    expect(find.text('Calories prévues'), findsOneWidget);
    await tapOn(tester, find.text('Ajouter un élément').first);
    await tapOn(tester, find.text('Aliment'));
    await tapOn(tester, find.text('Pomme').last);
    await tapOn(tester, find.text('Skyr').last);
    await press(tester, 'Continuer (2)');
    expect(find.text('Déjà mangé'), findsNothing);
    await press(tester, 'Prévoir');
    expect(await MealRepository(db).mealsOn(user, tomorrow), isEmpty);
    // Un repas prévu par aliment, à la dernière quantité.
    expect(
      [
        for (final p in await plans.plansOn(user, tomorrow))
          (p.type, p.items.single.foodName, p.items.single.quantity),
      ],
      unorderedEquals([
        (MealType.breakfast, 'Pomme', 150.0),
        (MealType.breakfast, 'Skyr', 200.0),
      ]),
    );
    expect(find.text('Mangé'), findsNothing);
    await tapOn(tester, find.text('Pomme'));
    await tapOn(tester, find.byTooltip('Supprimer Pomme'));
    expect(await plans.plansOn(user, tomorrow), hasLength(1));
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(await plans.plansOn(user, tomorrow), hasLength(2));

    await tapOn(tester, find.text('Revenir à aujourd’hui'));
    expect(find.text('Aujourd’hui'), findsOneWidget);
    expect(find.text('Calories mangées'), findsOneWidget);
  });

  testWidgets('hier : un oubli s’ajoute comme mangé', (tester) async {
    final db = await startApp(tester);
    await tapOn(tester, find.byTooltip('Jour précédent'));
    expect(find.text('Hier'), findsOneWidget);
    await tapOn(tester, find.text('Ajouter un élément').last);
    await tapOn(tester, find.text('Aliment'));
    await tapOn(tester, find.text('Skyr').last);
    await press(tester, 'Continuer (1)');
    expect(find.text('Déjà mangé'), findsNothing);
    await press(tester, 'Ajouter');
    final meals = await MealRepository(db)
        .mealsOn(user, today.subtract(const Duration(days: 1)));
    expect(meals.single.type, MealType.dinner);
  });

  testWidgets('modifier un plat prévu ne touche pas le plat enregistré', (
    tester,
  ) async {
    final db = await startApp(tester);
    final plans = PlannedMealRepository(db);
    for (final id in ['p1', 'p2']) {
      await plans.savePlan(planned(id, recipeId: 'r1'));
    }
    await tester.pumpAndSettle();
    await tapOn(tester, find.text('Poulet riz').last);
    await tapOn(tester, find.byTooltip('Modifier le plat : Poulet riz').last);
    await tapOn(tester, find.byTooltip('Enlever Riz cuit'));
    await press(tester, 'Enregistrer');
    final saved = await plans.plansOn(user, today);
    expect(saved.where((p) => p.recipeId == null).single.items, hasLength(1));
    expect(saved.where((p) => p.recipeId == 'r1'), hasLength(1));
    final dish = await RecipeRepository(db).recipe('r1');
    expect(dish!.ingredients, hasLength(2));
  });

  testWidgets('ma semaine : mangé et prévu, puis ouverture d’un jour', (
    tester,
  ) async {
    final db = await startApp(tester);
    final later = today.add(const Duration(days: 7));
    await PlannedMealRepository(db)
        .savePlan(planned('p1', recipeId: 'r1', date: later));
    await tapOn(tester, find.byTooltip('Voir la semaine'));
    expect(find.text('665 kcal mangées'), findsOneWidget);
    await tapOn(tester, find.byTooltip('Semaine suivante'));
    await tapOn(tester, find.text('465 kcal prévues'));
    expect(find.text('Ma semaine'), findsNothing);
    expect(find.text(dayLabel(later)), findsOneWidget);
    expect(find.text('Poulet riz'), findsOneWidget);
    expect(find.text('Mangé'), findsNothing);
  });

  testWidgets('garde-manger : recherche, favoris, quantités facultatives', (
    tester,
  ) async {
    final db = await startApp(tester);
    final pantry = PantryRepository(db);
    await go(tester, 'Garde-manger');
    await press(tester, 'Ajouter des aliments');
    await tapOn(tester, find.text('Favoris'));
    expect(find.text('Pomme'), findsNothing);
    await tapOn(tester, find.text('Skyr'));
    await tapOn(tester, find.text('Aliments').last);
    await tapOn(tester, find.text('Poulet'));
    await press(tester, 'Continuer (2)');
    await tester.enterText(find.byType(TextField).last, '300');
    await tester.pumpAndSettle();

    // Retour : la sélection est gardée.
    await tapOn(tester, find.text('Retour').last);
    await press(tester, 'Continuer (2)');
    await tester.enterText(find.byType(TextField).last, '300');
    await press(tester, 'Ajouter');

    final items = {
      for (final p in await pantry.items(user)) p.foodId: p.availableQuantity,
    };
    expect(items, {'Skyr': null, 'Poulet': 300});
    expect(find.text('En stock'), findsOneWidget);
    expect(find.text('300 g'), findsOneWidget);
    // Poulet riz : il ne manque que le riz.
    expect(find.text('Il manque : riz cuit'), findsOneWidget);

    await tapOn(tester, find.text('300 g'));
    await tester.enterText(find.byType(TextField).last, '');
    await press(tester, 'Enregistrer');
    expect((await pantry.item(user, 'Poulet'))!.availableQuantity, isNull);
    await tapOn(tester, find.text('Poulet'));
    await tapOn(tester, find.text('Retirer du garde-manger'));
    expect(await pantry.items(user), hasLength(1));
  });

  testWidgets('prévoir depuis le garde-manger ouvre le jour', (tester) async {
    final db = await startApp(tester);
    await PantryRepository(db).setItem(stock(oats));
    await go(tester, 'Garde-manger');
    await tapOn(tester, find.text('Porridge'));
    await tapOn(tester, find.text('Déjeuner'));
    await press(tester, 'Prévoir');
    expect(find.text('Aujourd’hui'), findsOneWidget);
    final plan = (await PlannedMealRepository(db).plansOn(user, today)).single;
    expect(plan.type, MealType.lunch);
  });

  testWidgets('courses : depuis les plats prévus, puis rangées', (
    tester,
  ) async {
    final db = await startApp(tester);
    final shopping = ShoppingRepository(db);
    final pantry = PantryRepository(db);
    await PlannedMealRepository(db).savePlan(planned('p1', recipeId: 'r1'));
    await pantry.setItem(stock(rice));
    await shop(tester);
    expect(find.text('1 repas prévu, 1 article à acheter'), findsOneWidget);
    await press(tester, 'Créer la liste');

    // Le riz est en stock sans quantité : à vérifier, pas acheté d'office.
    expect(find.text('Courses'), findsOneWidget);
    var list = (await shopping.lists(user)).single;
    expect(list.items.map((i) => (i.name, i.quantity)), [('Poulet', 130)]);
    expect(find.text('Poulet riz'), findsOneWidget);
    expect(find.text('À vérifier chez toi'), findsOneWidget);

    // Un aliment de la liste, et un nom libre.
    await tapOn(tester, find.text('Ajouter des articles'));
    await tapOn(tester, find.text('Skyr'));
    await tester.enterText(find.byType(TextField), 'Essuie-tout');
    await tester.pumpAndSettle();
    await tapOn(tester, find.text('Ajouter « Essuie-tout »'));
    await press(tester, 'Continuer (2)');
    await press(tester, 'Ajouter');
    list = (await shopping.lists(user)).single;
    expect(list.items.map((i) => i.name), ['Poulet', 'Skyr', 'Essuie-tout']);
    expect(list.items.last.isFood, isFalse);

    await tapOn(tester, find.text('Poulet'));
    await tapOn(tester, find.text('Essuie-tout'));
    expect(find.text('2 sur 3'), findsOneWidget);
    await press(tester, 'Ranger au garde-manger (2)');
    expect((await pantry.item(user, 'Poulet'))!.availableQuantity, 130);
    list = (await shopping.lists(user)).single;
    expect(list.items.map((i) => i.name), ['Skyr']);

    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(await pantry.item(user, 'Poulet'), isNull);
    expect(find.text('2 sur 3'), findsOneWidget);
  });

  testWidgets('refaire la liste garde les articles écrits à la main', (
    tester,
  ) async {
    final db = await startApp(tester);
    final shopping = ShoppingRepository(db);
    await PlannedMealRepository(db).savePlan(planned('p1', recipeId: 'r2'));
    await go(tester, 'Courses');
    await tapOn(tester, find.text('Partir d’une liste vide'));
    await tapOn(tester, find.text('Ajouter des articles'));
    await tester.enterText(find.byType(TextField), 'Sel');
    await tester.pumpAndSettle();
    await tapOn(tester, find.text('Ajouter « Sel »'));
    await press(tester, 'Continuer (1)');
    await press(tester, 'Ajouter');
    await shop(tester);
    expect(find.textContaining('sera remplacée'), findsOneWidget);
    await press(tester, 'Créer la liste');
    final list = (await shopping.lists(user)).single;
    expect(list.items.map((i) => i.name), ['Flocons d’avoine', 'Sel']);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect((await shopping.lists(user)).single.name, 'Ma liste');
  });

  testWidgets('remplacer un article change aussi l’aliment prévu', (
    tester,
  ) async {
    final db = await startApp(tester);
    final plans = PlannedMealRepository(db);
    final turkey = food('Dinde', 150, 0, 30, 3);
    await FoodRepository(db).saveFood(turkey, userId: user);
    await FavoriteRepository(db)
        .addFood(FavoriteFood.fromFood(userId: user, food: turkey, now: now));
    await plans.savePlan(planned('p1', items: [item(chicken, 130)]));
    await go(tester, 'Courses');
    await press(tester, 'Préparer ma liste');
    await press(tester, 'Créer la liste');
    await tapOn(tester, find.byTooltip('Options pour Poulet'));
    await tapOn(tester, find.text('Dinde'));
    final list = (await ShoppingRepository(db).lists(user)).single;
    expect(list.items.single.name, 'Dinde');
    expect(
      (await plans.plansOn(user, today)).single.items.single.foodName,
      'Dinde',
    );
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(
      (await plans.plansOn(user, today)).single.items.single.foodName,
      'Poulet',
    );
  });

  testWidgets('petit écran et gros texte : rien ne déborde', (tester) async {
    final db = await startApp(
      tester,
      textScale: 1.8,
      size: const Size(340, 720),
    );
    await PlannedMealRepository(db).savePlan(planned('p1', recipeId: 'r1'));
    await PantryRepository(db).setItem(stock(rice));
    await go(tester, 'Mes repas');
    await tapOn(tester, find.text('Ajouter un élément').first);
    await tapOn(tester, find.text('Plat'));
    await tapOn(tester, find.text('Porridge'));
    await tapOn(tester, find.text('Retour').last);
    await tapOn(tester, find.text('Retour').last);
    await tapOn(tester, find.byTooltip('Voir la semaine'));
    await press(tester, 'Préparer mes courses');
    await press(tester, 'Créer la liste');
    await tapOn(tester, find.byTooltip('Options pour Poulet'));
    await tapOn(tester, find.text('Retour').last);
    await go(tester, 'Garde-manger');
    await tapOn(tester, find.text('En stock'));
    await tapOn(tester, find.text('Annuler').last);
    await tapOn(tester, find.text('Poulet riz'));
    expect(tester.takeException(), isNull);
  });
}
