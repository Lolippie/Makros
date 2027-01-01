import 'package:makros_models/models.dart';

import '../repositories/food_repository.dart';
import 'off_product.dart';
import 'open_food_facts_client.dart';

/// Résultat d'une recherche par code-barres.
sealed class BarcodeLookup {
  const BarcodeLookup();
}

/// Aliment utilisable (depuis le cache local ou Open Food Facts).
final class BarcodeFound extends BarcodeLookup {
  const BarcodeFound(this.food, {required this.fromCache});
  final Food food;
  final bool fromCache;
}

/// Fiche trouvée mais incomplète ou douteuse : à compléter ou confirmer
/// par l'utilisateur avant usage (FOOD-07). Rien n'est mis en cache.
final class BarcodeIncomplete extends BarcodeLookup {
  const BarcodeIncomplete(this.product);
  final OffProduct product;
}

/// Produit inconnu d'Open Food Facts : proposer une saisie manuelle.
final class BarcodeNotFound extends BarcodeLookup {
  const BarcodeNotFound(this.barcode);
  final String barcode;
}

/// Résultats d'une recherche d'aliment.
class FoodSearchResult {
  const FoodSearchResult({required this.local, required this.online});

  /// Aliments déjà disponibles hors ligne (personnels ou en cache).
  final List<Food> local;

  /// Candidats Open Food Facts absents du cache : choisir l'un d'eux
  /// appelle [OpenFoodFactsService.lookupBarcode]. Vide hors ligne.
  final List<OffSearchHit> online;
}

/// Accès aux aliments Open Food Facts avec cache local (FoodRepository).
///
/// - Code-barres : la fiche personnelle de l'utilisateur, puis le cache,
///   priment sur le réseau ; un produit déjà scanné marche hors ligne.
/// - Seules les fiches complètes et plausibles sont mises en cache.
/// - Le cache n'est jamais synchronisé (aliments sans userId).
class OpenFoodFactsService {
  OpenFoodFactsService(this._client, this._foods);

  final OpenFoodFactsClient _client;
  final FoodRepository _foods;

  /// [save] : faux pour montrer la fiche avant de l'ajouter aux aliments.
  Future<BarcodeLookup> lookupBarcode(
    String userId,
    String barcode, {
    bool forceRefresh = false,
    bool save = true,
  }) async {
    final code = normalizeBarcode(barcode);
    if (!forceRefresh) {
      final cached = await _foods.byBarcode(userId, code);
      if (cached != null) return BarcodeFound(cached, fromCache: true);
    }
    final product = await _client.productByBarcode(code);
    if (product == null) return BarcodeNotFound(code);
    final food = product.toFood();
    if (food == null) return BarcodeIncomplete(product);
    if (save) await _foods.saveFood(food, source: FoodSource.openFoodFacts);
    return BarcodeFound(food, fromCache: false);
  }

  /// Recherche locale d'abord (instantanée, hors ligne), puis en ligne si
  /// possible. Un échec réseau ne masque pas les résultats locaux : il est
  /// signalé par [onlineError]. [brand] ne sert qu'à la recherche en ligne.
  Future<({FoodSearchResult result, OpenFoodFactsException? onlineError})>
  search(String userId, String query, {String? brand}) async {
    final local = await _foods.search(userId, query);
    final localBarcodes = {for (final f in local) f.barcode};
    try {
      final hits = await _client.search(
        [query, ?brand].map((t) => t.trim()).join(' ').trim(),
        pageSize: 50,
      );
      return (
        result: FoodSearchResult(
          local: local,
          online: [
            for (final hit in hits)
              if (!localBarcodes.contains(hit.barcode)) hit,
          ],
        ),
        onlineError: null,
      );
    } on OpenFoodFactsException catch (error) {
      return (
        result: FoodSearchResult(local: local, online: const []),
        onlineError: error,
      );
    }
  }
}
