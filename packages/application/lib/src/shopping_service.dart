import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

class GeneratedShoppingList {
  const GeneratedShoppingList({required this.list, required this.needs});

  /// Liste enregistrée (articles à acheter seulement).
  final ShoppingList list;

  /// Détail du calcul : aliments supposés en stock
  /// ([ShoppingNeed.assumedCovered]), repas à recette introuvable.
  final ShoppingNeeds needs;
}

class PutAwayReport {
  const PutAwayReport({required this.pantry, required this.freeItems});

  /// Articles du garde-manger créés ou mis à jour.
  final List<PantryItem> pantry;

  /// Articles achetés sans aliment (« sel ») : rien à ranger.
  final List<ShoppingItem> freeItems;
}

/// Courses (SHOP-01/02/04) : génération depuis les repas prévus d'une
/// période, et « ranger les courses » sur demande.
class ShoppingService {
  ShoppingService({
    required this.shopping,
    required this.plans,
    required this.recipes,
    required this.pantry,
    required this.newId,
    this.clock = systemClock,
  });

  final ShoppingRepository shopping;
  final PlannedMealRepository plans;
  final RecipeRepository recipes;
  final PantryRepository pantry;
  final String Function() newId;
  final Clock clock;

  /// Crée une liste avec ce qu'il faut acheter pour les repas prévus non
  /// mangés de [from] à [to] inclus, garde-manger déduit.
  Future<GeneratedShoppingList> generate({
    required String userId,
    required DateTime from,
    required DateTime to,
    required String name,
  }) async {
    final needs = shoppingNeeds(
      plans: await plans.plansBetween(userId, from, to),
      recipes: {for (final r in await recipes.recipes(userId)) r.id: r},
      pantry: await pantry.items(userId),
    );
    final list = shoppingListFromNeeds(
      id: newId(),
      userId: userId,
      name: name,
      fromDate: from,
      toDate: to,
      needs: needs,
      newId: newId,
      now: clock(),
    );
    await shopping.saveList(list);
    return GeneratedShoppingList(list: list, needs: needs);
  }

  /// Ajoute au garde-manger les articles achetés et pas encore rangés de
  /// la liste.
  Future<PutAwayReport> putAway(String userId, String listId) async {
    final list = await shopping.list(userId, listId);
    if (list == null) throw StateError('Liste $listId introuvable.');
    final ready = [
      for (final i in list.items)
        if (i.readyForPantry) i,
    ];
    final updated = putAwayPurchases(
      userId: userId,
      items: ready,
      pantry: await pantry.items(userId),
      now: clock(),
    );
    if (ready.isNotEmpty) {
      await shopping.recordPutAway(
        itemIds: [for (final i in ready) i.id],
        pantry: updated,
      );
    }
    return PutAwayReport(
      pantry: updated,
      freeItems: [
        for (final i in list.items)
          if (i.status == ShoppingItemStatus.purchased && !i.isFood) i,
      ],
    );
  }
}
