import 'dart:convert';

import 'package:drift/native.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

/// Fiche au format de l'API v2 (champs demandés uniquement).
Map<String, Object?> spreadJson({Map<String, Object?>? nutriments}) => {
  'code': '3017620422003',
  'product_name': 'Nutella',
  'product_name_fr': 'Pâte à tartiner noisettes cacao',
  'brands': 'Nutella, Ferrero',
  'image_front_small_url': 'https://images.openfoodfacts.org/x.jpg',
  'product_quantity_unit': 'g',
  'serving_quantity': 15,
  'nutriments':
      nutriments ??
      {
        'energy-kcal_100g': 539,
        'proteins_100g': 6.3,
        'carbohydrates_100g': 57.5,
        'fat_100g': 30.9,
        'sugars_100g': 56.3,
        'saturated-fat_100g': 10.6,
        'salt_100g': 0.107,
        // Fibres absentes de la fiche : doivent rester inconnues.
      },
};

void main() {
  group('Codes-barres', () {
    test('EAN-13, EAN-8, UPC-A valides ; espaces ignorés', () {
      expect(normalizeBarcode('3017620422003'), '3017620422003');
      expect(normalizeBarcode('3017 6204 22003'), '3017620422003');
      expect(normalizeBarcode('96385074'), '96385074');
      expect(normalizeBarcode('036000291452'), '036000291452');
    });

    test('clé de contrôle, longueur ou caractères invalides refusés', () {
      for (final bad in ['3017620422004', '12345', 'ABCDEFGH', '']) {
        expect(() => normalizeBarcode(bad), throwsArgumentError, reason: bad);
      }
    });
  });

  group('OffProduct', () {
    test('fiche complète → Food pour 100 g, fibres inconnues, portion', () {
      final product = OffProduct.fromJson(spreadJson());
      expect(product.isComplete, isTrue);
      final food = product.toFood()!;
      expect(food.id, 'off-3017620422003');
      expect(food.name, 'Pâte à tartiner noisettes cacao (Nutella)');
      expect(food.nutritionBasis, NutritionBasis.per100g);
      expect(food.servingSize, 15);
      expect(food.macros.calories, 539);
      expect(food.macros.fiber, isNull);
      expect(food.secondaryNutrients!.sugars, 56.3);
      expect(food.secondaryNutrients!.salt, 0.107);
    });

    test('boisson en ml → pour 100 ml', () {
      final product = OffProduct.fromJson({
        ...spreadJson(),
        'product_quantity_unit': 'ml',
      });
      expect(product.toFood()!.nutritionBasis, NutritionBasis.per100ml);
    });

    test('unité absente : déduite de la quantité en texte', () {
      OffProduct product(String quantity) => OffProduct.fromJson({
        ...spreadJson(),
        'product_quantity_unit': null,
        'quantity': quantity,
      });
      expect(product('330 ml').nutritionBasis, NutritionBasis.per100ml);
      expect(product('1,5 L').nutritionBasis, NutritionBasis.per100ml);
      expect(product('25cl').nutritionBasis, NutritionBasis.per100ml);
      expect(product('400 g e').nutritionBasis, NutritionBasis.per100g);
      expect(product('lot de 6').nutritionBasis, NutritionBasis.per100g);
    });

    test('énergie en kJ seulement : convertie en kcal', () {
      final product = OffProduct.fromJson(
        spreadJson(
          nutriments: {
            'energy-kj_100g': 418.4,
            'proteins_100g': 1,
            'carbohydrates_100g': 20,
            'fat_100g': 0,
          },
        ),
      );
      expect(product.calories, closeTo(100, 1e-9));
    });

    test(
      'nombres en chaîne avec virgule acceptés, valeurs invalides = null',
      () {
        final product = OffProduct.fromJson(
          spreadJson(
            nutriments: {
              'energy-kcal_100g': '250',
              'proteins_100g': '4,5',
              'carbohydrates_100g': 30,
              'fat_100g': 'n/a',
              'fiber_100g': -2,
            },
          ),
        );
        expect(product.protein, 4.5);
        expect(product.fat, isNull);
        expect(product.fiber, isNull);
        expect(product.missingFields, [OffMissingField.fat]);
        expect(product.toFood(), isNull, reason: 'jamais de 0 inventé');
      },
    );

    test('valeurs aberrantes : fiche non utilisable sans confirmation', () {
      final product = OffProduct.fromJson(
        spreadJson(
          nutriments: {
            'energy-kcal_100g': 2100,
            'proteins_100g': 6,
            'carbohydrates_100g': 57,
            'fat_100g': 31,
          },
        ),
      );
      expect(product.missingFields, isEmpty);
      expect(product.implausibleValues, ['énergie']);
      expect(product.isComplete, isFalse);
      expect(product.toFood(), isNull);
    });

    test('sans nom : incomplète', () {
      final json = spreadJson()
        ..remove('product_name')
        ..remove('product_name_fr');
      expect(OffProduct.fromJson(json).missingFields, [OffMissingField.name]);
    });
  });

  group('Client et service avec cache', () {
    late MakrosDatabase db;
    late FoodRepository foods;
    late List<http.Request> requests;
    late http.Response Function(http.Request) respond;

    OpenFoodFactsService service() => OpenFoodFactsService(
      OpenFoodFactsClient(
        httpClient: MockClient((r) async {
          requests.add(r);
          return respond(r);
        }),
        userAgent: 'Makros/test',
      ),
      foods,
    );

    http.Response json(Object body, {int status = 200}) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json'},
    );

    setUp(() {
      db = MakrosDatabase(NativeDatabase.memory());
      foods = FoodRepository(db, clock: () => DateTime.utc(2026, 12, 3));
      requests = [];
      respond = (_) => json({'status': 1, 'product': spreadJson()});
    });
    tearDown(() => db.close());

    test('code-barres : réseau puis cache hors ligne', () async {
      final first = await service().lookupBarcode('u1', '3017620422003');
      expect(first, isA<BarcodeFound>());
      expect((first as BarcodeFound).fromCache, isFalse);
      final request = requests.single;
      expect(request.url.path, '/api/v2/product/3017620422003.json');
      expect(request.headers['User-Agent'], 'Makros/test');
      expect(request.url.queryParameters['fields'], contains('nutriments'));

      // Hors ligne : le réseau échoue, le cache répond.
      respond = (_) => throw const SocketLikeException();
      final second = await service().lookupBarcode('u1', '3017620422003');
      expect((second as BarcodeFound).fromCache, isTrue);
      expect(second.food.macros.calories, 539);
      expect(requests, hasLength(1));
    });

    test('cache jamais synchronisé (aliment sans utilisateur)', () async {
      await service().lookupBarcode('u1', '3017620422003');
      final row = await db.select(db.foods).getSingle();
      expect(row.userId, isNull);
      expect(row.source, 'openFoodFacts');
      expect(row.sugars, 56.3);
    });

    test('produit inconnu et fiche incomplète : rien en cache', () async {
      respond = (_) => json({'status': 0, 'status_verbose': 'not found'});
      expect(
        await service().lookupBarcode('u1', '3017620422003'),
        isA<BarcodeNotFound>(),
      );
      respond = (_) => json({
        'status': 1,
        'product': spreadJson(nutriments: {'energy-kcal_100g': 500}),
      });
      final incomplete = await service().lookupBarcode('u1', '3017620422003');
      expect(incomplete, isA<BarcodeIncomplete>());
      expect(
        (incomplete as BarcodeIncomplete).product.missingFields,
        containsAll([OffMissingField.protein, OffMissingField.fat]),
      );
      expect(await db.select(db.foods).get(), isEmpty);
    });

    test('code-barres invalide : aucune requête', () async {
      await expectLater(
        service().lookupBarcode('u1', '3017620422004'),
        throwsArgumentError,
      );
      expect(requests, isEmpty);
    });

    test('erreurs typées : limite, serveur, réseau', () async {
      for (final (response, code) in [
        (() => json({}, status: 429), OffErrorCode.rateLimited),
        (() => json({}, status: 503), OffErrorCode.server),
        (() => throw const SocketLikeException(), OffErrorCode.network),
      ]) {
        respond = (_) => response();
        await expectLater(
          service().lookupBarcode('u1', '3017620422003'),
          throwsA(
            isA<OpenFoodFactsException>().having((e) => e.code, 'code', code),
          ),
        );
      }
    });

    // Format réel de search.openfoodfacts.org (vérifié le 3 décembre 2026).
    Map<String, Object?> hits() => {
      'hits': [
        {
          'code': '3701969702857',
          'brands': ['xx:greenweez'],
          'product_name': 'Flocon avoine',
        },
        {
          'code': '9916080022652',
          'brands': 'U, Système U',
          'product_name': 'Flocons avoine',
        },
        {'code': 'pas-un-code', 'product_name': 'Ignoré'},
        {'code': '3017620422003', 'product_name': '   '},
      ],
      'page': 1,
      'count': 4,
    };

    test('recherche : candidats en ligne, marques nettoyées', () async {
      respond = (_) => json(hits());
      final out = await service().search('u1', '  flocons avoine ');
      expect(out.onlineError, isNull);
      expect(out.result.online.map((h) => h.displayName), [
        'Flocon avoine (Greenweez)',
        'Flocons avoine (U)',
      ]);
      final request = requests.single;
      expect(request.url.host, 'search.openfoodfacts.org');
      expect(request.url.queryParameters['q'], 'flocons avoine');
      expect(request.headers['User-Agent'], 'Makros/test');
      // Choisir un candidat : fiche complète lue par code-barres.
      respond = (_) => json({
        'status': 1,
        'product': {...spreadJson(), 'product_name_fr': 'Flocon avoine'},
      });
      final picked = await service().lookupBarcode(
        'u1',
        out.result.online.first.barcode,
      );
      expect(picked, isA<BarcodeFound>());
    });

    test('recherche : le cache local d’abord, sans doublon en ligne', () async {
      await service().lookupBarcode('u1', '3017620422003');
      respond = (_) => json({
        'hits': [
          {'code': '3017620422003', 'product_name': 'Pâte à tartiner'},
          {'code': '9916080022652', 'product_name': 'Pâte à tartiner U'},
        ],
      });
      final out = await service().search('u1', 'tartiner');
      expect(out.result.local.single.barcode, '3017620422003');
      expect(out.result.online.single.barcode, '9916080022652');
    });

    test('hors ligne ou maintenance : résultats locaux + erreur', () async {
      await service().lookupBarcode('u1', '3017620422003');
      // Page de maintenance HTML renvoyée avec un statut 200.
      respond = (_) => http.Response(
        '<!DOCTYPE html><title>Page temporarily unavailable</title>',
        200,
      );
      final out = await service().search('u1', 'tartiner');
      expect(out.result.local, hasLength(1));
      expect(out.result.online, isEmpty);
      expect(out.onlineError!.code, OffErrorCode.invalidResponse);

      respond = (_) => throw const SocketLikeException();
      final offline = await service().search('u1', 'tartiner');
      expect(offline.result.local, hasLength(1));
      expect(offline.onlineError!.code, OffErrorCode.network);
    });

    test('recherche avec marque ; fiche lue sans être enregistrée', () async {
      respond = (_) => json({'hits': <Object>[]});
      await service().search('u1', 'skyr', brand: ' danone ');
      expect(requests.single.url.queryParameters['q'], 'skyr danone');
      respond = (_) => json({'status': 1, 'product': spreadJson()});
      final found = await service().lookupBarcode(
        'u1',
        '3017620422003',
        save: false,
      );
      expect(found, isA<BarcodeFound>());
      expect((await service().search('u1', 'tartiner')).result.local, isEmpty);
    });

    test('classement : fiches vides ou incohérentes retirées, valeurs '
        'typiques en tête', () {
      OffSearchHit hit(int i, String name, List<double?> v, [String? brand]) {
        final body = '30000000000$i';
        var sum = 0;
        for (var k = 0; k < 12; k++) {
          sum += int.parse(body[k]) * (k.isOdd ? 3 : 1);
        }
        return OffSearchHit.tryParse({
          'code': '$body${(10 - sum % 10) % 10}',
          'product_name': name,
          'brands': brand,
          'nutriments': {
            'energy-kcal_100g': v[0],
            'proteins_100g': v[1],
            'carbohydrates_100g': v[2],
            'fat_100g': v[3],
          },
        })!;
      }

      // Valeurs réelles d'une recherche « pomme » (1er janvier 2027).
      final ranked = rankSearchHits('pomme', [
        hit(0, 'Pomme', [455, 7.2, 71, 15]),
        hit(1, 'Pomme', [0, 15, .1, 0]),
        hit(2, 'Pomme', [53.3, 0, 14.7, 0]),
        hit(3, 'Pomme', [null, null, null, null]),
        hit(4, 'Compote de pommes', [68, .3, 15, .3]),
        hit(5, 'Pommes', [52, .25, 11.6, .25]),
        hit(6, 'Pommes', [52, .25, 11.6, .25]),
        hit(7, 'Pomme', [51.8, .5, 11.2, .5], 'Casino'),
      ]);
      // La médiane de [51,8 ; 52 ; 53,3 ; 455] est 53,3.
      expect(ranked.map((h) => h.macros!.calories), [53.3, 52, 51.8, 455, 68]);
    });

    test('codes propres à un magasin', () {
      expect(isStoreBarcode('2000000053363'), isTrue);
      expect(isStoreBarcode('0201504013323'), isTrue);
      expect(isStoreBarcode('3017620422003'), isFalse);
    });

    test('recherche trop courte : aucune requête', () async {
      final out = await service().search('u1', ' n ');
      expect(out.result.online, isEmpty);
      expect(requests, isEmpty);
    });
  });
}

/// Simule une coupure réseau (MockClient transmet l'exception).
class SocketLikeException implements Exception {
  const SocketLikeException();
}
