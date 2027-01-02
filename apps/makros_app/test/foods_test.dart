import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:makros_app/src/foods/food_sources.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import 'support.dart';

const code = '3017620422003';

Map<String, Object?> nutriments(num kcal, num p, num c, num f) => {
  'energy-kcal_100g': kcal,
  'proteins_100g': p,
  'carbohydrates_100g': c,
  'fat_100g': f,
};

Map<String, Object?> product(Map<String, Object?> values) => {
  'status': 1,
  'product': {
    'product_name_fr': 'Skyr vanille',
    'brands': 'Marque',
    'nutriments': values,
  },
};

void main() {
  late Object? Function(Uri url) answer;
  late List<Uri> requests;
  late void Function(String code) see;
  List<LabelText>? label;

  setUp(() {
    requests = [];
    label = null;
    answer = (_) => product(nutriments(78, 9.5, 8.8, .2));
  });

  List<Override> fakes() => [
    httpClientProvider.overrideWithValue(
      MockClient((request) async {
        requests.add(request.url);
        final body = answer(request.url);
        if (body == null) throw http.ClientException('hors ligne');
        return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
      }),
    ),
    barcodeCameraProvider.overrideWithValue((onCode) {
      see = onCode;
      return const SizedBox.expand();
    }),
    labelPhotoProvider.overrideWithValue(() async => label),
  ];

  Future<void> tap(WidgetTester tester, String text) async {
    final found = find.text(text).last;
    await tester.ensureVisible(found);
    await tester.pumpAndSettle();
    await tester.tap(found);
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.descendant(
    of: find.bySemanticsLabel(label),
    matching: find.byType(EditableText),
  );

  Future<MakrosDatabase> openFoods(
    WidgetTester tester, {
    String? way,
    double textScale = 1,
    Size size = const Size(390, 844),
  }) async {
    final db = await startApp(
      tester,
      overrides: fakes(),
      textScale: textScale,
      size: size,
    );
    await tester.tap(find.byTooltip('Ouvrir le menu'));
    await tester.pumpAndSettle();
    await tap(tester, 'Aliments');
    if (way != null) {
      await tap(tester, 'Ajouter un aliment');
      await tap(tester, way);
    }
    return db;
  }

  Future<void> scan(WidgetTester tester, [String value = code]) async {
    see(value);
    await tester.pumpAndSettle();
  }

  testWidgets('scan : rien d’enregistré avant « Ajouter », puis hors ligne', (
    tester,
  ) async {
    final db = await openFoods(tester, way: 'Scanner un produit');
    final foods = FoodRepository(db);
    await scan(tester, '301762042200'); // Lecture partielle.
    expect(requests, isEmpty);
    await scan(tester);
    expect(find.text('Skyr vanille (Marque)'), findsOneWidget);
    expect(await foods.byBarcode(user, code), isNull);

    // Fiche refermée, produit toujours devant la caméra : elle reste fermée.
    await tap(tester, 'Retour');
    await scan(tester);
    expect(find.text('Skyr vanille (Marque)'), findsNothing);
    expect(requests, hasLength(1));

    await tap(tester, 'Taper le numéro');
    await tester.enterText(find.byType(TextField).last, '3017620422004');
    await tap(tester, 'Chercher');
    expect(find.textContaining('pas valide'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, code);
    await tap(tester, 'Chercher');
    await tap(tester, 'Ajouter');
    expect(find.textContaining('est dans tes aliments'), findsOneWidget);
    expect((await foods.byBarcode(user, code))!.macros.calories, 78);

    answer = (_) => null;
    await tap(tester, 'Ajouter un aliment');
    await tap(tester, 'Scanner un produit');
    await scan(tester);
    expect(find.textContaining('Déjà dans tes aliments'), findsOneWidget);
  });

  testWidgets('scan hors ligne, puis code propre au magasin', (tester) async {
    await openFoods(tester, way: 'Scanner un produit');
    answer = (_) => null;
    await scan(tester);
    expect(find.textContaining('Pas de connexion'), findsOneWidget);
    answer = (_) => product(nutriments(78, 9.5, 8.8, .2));
    await scan(tester);
    await tap(tester, 'Retour');
    final sent = requests.length;
    await scan(tester, '2000000053363');
    expect(find.textContaining('propre au magasin'), findsOneWidget);
    expect(requests, hasLength(sent));
  });

  testWidgets('fiche incomplète : la photo remplit, l’utilisateur valide', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    answer = (_) => product({'energy-kcal_100g': 78});
    final db = await openFoods(tester, way: 'Scanner un produit');
    await scan(tester);
    expect(find.text('Compléter la fiche'), findsOneWidget);
    await tap(tester, 'Photographier le tableau');
    expect(find.textContaining('Lu sur ta photo'), findsNothing);

    label = [];
    await tap(tester, 'Photographier le tableau');
    expect(find.textContaining('rien pu lire'), findsOneWidget);

    LabelText at(String text, double y) =>
        LabelText(text, left: 0, top: y, right: 200, bottom: y + 20);
    label = [
      at('Pour 100 g', 0),
      at('Matières grasses 0,2 g', 40),
      at('Glucides 8,8 g', 80),
      at('Protéines 9,5 g', 120),
    ];
    await tap(tester, 'Photographier le tableau');
    expect(find.textContaining('Lu sur ta photo'), findsOneWidget);
    await tester.ensureVisible(field('Protéines (g)'));
    await tester.enterText(field('Protéines (g)'), '9,6');
    await tap(tester, 'Enregistrer');
    final saved = (await FoodRepository(db).byBarcode(user, code))!;
    expect(saved.name, 'Skyr vanille (Marque)');
    expect(saved.macros.calories, 78);
    expect(saved.macros.protein, 9.6);
    expect(saved.macros.fat, .2);
    handle.dispose();
  });

  testWidgets('produit inconnu : créé avec son code-barres', (tester) async {
    final handle = tester.ensureSemantics();
    answer = (_) => {'status': 0};
    final db = await openFoods(tester, way: 'Scanner un produit');
    await scan(tester);
    expect(find.text('Produit inconnu'), findsOneWidget);
    await tap(tester, 'L’ajouter');
    for (final (name, value) in [
      ('Nom', 'Biscuit'),
      ('Énergie (kcal)', '100'),
      ('Matières grasses (g)', '20'),
      ('Glucides (g)', '60'),
      ('Protéines (g)', '6'),
    ]) {
      await tester.ensureVisible(field(name));
      await tester.enterText(field(name), value);
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('trop basses'), findsOneWidget);
    await tester.enterText(field('Énergie (kcal)'), '444');
    await tester.pumpAndSettle();
    expect(find.textContaining('trop basses'), findsNothing);
    await tap(tester, 'Enregistrer');
    expect((await FoodRepository(db).byBarcode(user, code))!.name, 'Biscuit');
    handle.dispose();
  });

  testWidgets('recherche par nom et marque : fiches douteuses masquées', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    answer = (url) => url.path == '/search'
        ? {
            'hits': [
              {
                'code': '9916080022652',
                'product_name': 'Skyr faux',
                'nutriments': nutriments(3, 3.5, 80, 14),
              },
              {
                'code': code,
                'product_name': 'Skyr vanille',
                'brands': ['xx:marque'],
                'nutriments': nutriments(78, 9.5, 8.8, .2),
              },
            ],
          }
        : product(nutriments(78, 9.5, 8.8, .2));
    final db = await openFoods(tester, way: 'Chercher par nom');
    await tester.enterText(field('Nom'), 'skyr');
    await tester.enterText(field('Marque (facultatif)'), 'marque');
    await tester.pumpAndSettle();
    await tap(tester, 'Chercher');
    expect(requests.single.queryParameters['q'], 'skyr marque');
    expect(find.text('Skyr faux'), findsNothing);
    await tap(tester, 'Skyr vanille');
    await tap(tester, 'Ajouter');
    expect(await FoodRepository(db).byBarcode(user, code), isNotNull);
    handle.dispose();
  });

  testWidgets('scan depuis le + : quantité, puis repas', (tester) async {
    final db = await startApp(tester, overrides: fakes());
    await tester.tap(find.byTooltip('Ajouter à ma journée'));
    await tester.pumpAndSettle();
    await tap(tester, 'Scanner');
    await scan(tester);
    await tap(tester, 'Ajouter');
    expect(find.text('Quantités et repas'), findsOneWidget);
    await tester.tap(find.text('Dîner').last);
    await tester.pumpAndSettle();
    await tap(tester, 'Ajouter');
    final meals = await MealRepository(db).mealsOn(user, today);
    final dinner = meals.firstWhere((m) => m.type == MealType.dinner);
    expect(dinner.items.single.foodName, 'Skyr vanille (Marque)');
  });

  testWidgets('étoile : ajoute aux favoris', (tester) async {
    final db = await openFoods(tester);
    await tester.tap(find.byTooltip('Ajouter Poulet aux favoris'));
    await tester.pumpAndSettle();
    expect(await FavoriteRepository(db).foods(user), hasLength(2));
  });

  testWidgets('petit écran et gros texte : rien ne déborde', (tester) async {
    answer = (_) => {'status': 0};
    await openFoods(
      tester,
      way: 'Scanner un produit',
      textScale: 1.8,
      size: const Size(320, 640),
    );
    await scan(tester);
    await tap(tester, 'L’ajouter');
    expect(find.text('Créer un aliment'), findsOneWidget);
    await tap(tester, 'Annuler');
    await tester.tap(find.byTooltip('Retour'));
    await tester.pumpAndSettle();
    await tap(tester, 'Ajouter un aliment');
    await tap(tester, 'Chercher par nom');
    expect(tester.takeException(), isNull);
  });
}
