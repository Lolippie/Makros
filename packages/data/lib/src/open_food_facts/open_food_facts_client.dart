import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'off_product.dart';

/// Erreur d'accès à Open Food Facts, présentable à l'utilisateur.
enum OffErrorCode { network, rateLimited, server, invalidResponse }

class OpenFoodFactsException implements Exception {
  const OpenFoodFactsException(this.code, [this.detail]);
  final OffErrorCode code;
  final String? detail;

  @override
  String toString() =>
      'OpenFoodFactsException($code${detail == null ? '' : ', $detail'})';
}

/// Client de l'API publique d'Open Food Facts (lecture seule, sans compte).
///
/// Règles de l'API respectées : User-Agent identifiant l'app, champs
/// demandés limités au nécessaire, limite de requêtes signalée (HTTP 429).
/// Limites publiées : ~100 lectures de produit et ~10 recherches par minute.
class OpenFoodFactsClient {
  OpenFoodFactsClient({
    required http.Client httpClient,
    required this.userAgent,
    Uri? baseUri,
    Uri? searchUri,
    this.timeout = const Duration(seconds: 10),
  }) : _http = httpClient,
       _base = baseUri ?? Uri.parse('https://world.openfoodfacts.org'),
       _searchBase = searchUri ?? Uri.parse('https://search.openfoodfacts.org');

  final http.Client _http;
  final Uri _base;

  /// Moteur de recherche « search-a-licious » : l'ancien /cgi/search.pl
  /// répond souvent par une page de maintenance (vérifié le 3 décembre 2026).
  final Uri _searchBase;

  /// Ex. `Makros/1.0 (contact)` : demandé par Open Food Facts pour
  /// identifier les applications.
  final String userAgent;
  final Duration timeout;

  static const _fields = [
    'code',
    'product_name',
    'product_name_fr',
    'brands',
    'image_front_small_url',
    'product_quantity_unit',
    // Sans « quantity », l'API omet product_quantity_unit dès que
    // « nutriments » est demandé (constaté le 3 décembre 2026).
    'quantity',
    'nutrition_data_per',
    'serving_quantity',
    'nutriments',
  ];

  /// Fiche d'un code-barres, ou null si le produit est inconnu.
  Future<OffProduct?> productByBarcode(String barcode) async {
    final code = normalizeBarcode(barcode);
    final uri = _base.replace(
      path: '/api/v2/product/$code.json',
      queryParameters: {'fields': _fields.join(',')},
    );
    final body = await _getJson(uri, allowNotFound: true);
    if (body == null) return null;
    final status = body['status'];
    final product = body['product'];
    if (status != 1 || product is! Map) return null;
    return OffProduct.fromJson({
      ...product.cast<String, Object?>(),
      'code': code,
    });
  }

  /// Recherche plein texte (FOOD-01), résultats en français d'abord. La
  /// fiche complète est lue ensuite par [productByBarcode] pour celui choisi.
  Future<List<OffSearchHit>> search(String query, {int pageSize = 20}) async {
    final text = query.trim();
    if (text.length < 2) return const [];
    final uri = _searchBase.replace(
      path: '/search',
      queryParameters: {
        'q': text,
        'page_size': '${pageSize.clamp(1, 50)}',
        'langs': 'fr',
        'fields': 'code,product_name,brands,nutriments',
      },
    );
    final body = await _getJson(uri);
    final hits = body?['hits'];
    if (hits is! List) {
      throw const OpenFoodFactsException(OffErrorCode.invalidResponse);
    }
    return [
      for (final hit in hits)
        if (hit is Map) ?OffSearchHit.tryParse(hit.cast<String, Object?>()),
    ];
  }

  Future<Map<String, Object?>?> _getJson(
    Uri uri, {
    bool allowNotFound = false,
  }) async {
    final http.Response response;
    try {
      response = await _http
          .get(
            uri,
            headers: {'User-Agent': userAgent, 'Accept': 'application/json'},
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const OpenFoodFactsException(OffErrorCode.network, 'délai dépassé');
    } on Exception catch (e) {
      throw OpenFoodFactsException(OffErrorCode.network, '$e');
    }
    if (response.statusCode == 404 && allowNotFound) return null;
    if (response.statusCode == 429) {
      throw const OpenFoodFactsException(OffErrorCode.rateLimited);
    }
    if (response.statusCode >= 500) {
      throw OpenFoodFactsException(
        OffErrorCode.server,
        'HTTP ${response.statusCode}',
      );
    }
    if (response.statusCode != 200) {
      throw OpenFoodFactsException(
        OffErrorCode.invalidResponse,
        'HTTP ${response.statusCode}',
      );
    }
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map) throw const FormatException('objet attendu');
      return decoded.cast<String, Object?>();
    } on FormatException catch (e) {
      throw OpenFoodFactsException(OffErrorCode.invalidResponse, e.message);
    }
  }
}

/// Vrai si [raw] passe [normalizeBarcode].
bool isBarcode(String raw) {
  try {
    normalizeBarcode(raw);
    return true;
  } on ArgumentError {
    return false;
  }
}

/// Code attribué par un magasin (balance, rayon à la coupe) : le même peut
/// désigner un autre produit ailleurs, et il contient souvent le prix.
bool isStoreBarcode(String barcode) =>
    RegExp(r'^(2\d{12}|02\d{11}|2\d{11}|2\d{7})$').hasMatch(barcode);

/// Code-barres EAN-8, UPC-A (12), EAN-13 ou GTIN-14 avec clé de contrôle
/// valide ; les espaces sont ignorés. Lève [ArgumentError] sinon, avant
/// tout appel réseau.
String normalizeBarcode(String raw) {
  final code = raw.replaceAll(RegExp(r'\s'), '');
  if (!RegExp(r'^\d+$').hasMatch(code) ||
      !const {8, 12, 13, 14}.contains(code.length)) {
    throw ArgumentError.value(raw, 'barcode', 'code-barres invalide');
  }
  final digits = code.split('').map(int.parse).toList();
  final check = digits.removeLast();
  var sum = 0;
  for (var i = 0; i < digits.length; i++) {
    // Poids 3 et 1 en alternance, en partant du chiffre le plus à droite.
    final weight = (digits.length - i).isOdd ? 3 : 1;
    sum += digits[i] * weight;
  }
  if ((10 - sum % 10) % 10 != check) {
    throw ArgumentError.value(raw, 'barcode', 'clé de contrôle invalide');
  }
  return code;
}
