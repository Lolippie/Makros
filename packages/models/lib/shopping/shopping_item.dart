import '../alimentation/macros.dart';
import '../alimentation/quantity_unit.dart';
import 'shopping_item_status.dart';

/// Article d'une liste de courses (SHOP-01/02).
///
/// Décisions du 20 décembre 2026 :
/// - un article relié à un aliment porte une copie figée de ses valeurs
///   nutritionnelles, comme le garde-manger : « ranger les courses » peut
///   ainsi l'ajouter au garde-manger sur n'importe quel appareil ;
/// - un article libre (« sel », « sacs congélation ») n'a ni aliment ni
///   valeurs ;
/// - le magasin est un libellé libre, facultatif.
class ShoppingItem {
  ShoppingItem({
    required this.id,
    required this.shoppingListId,
    this.foodId,
    required this.name,
    this.nutritionBasis = NutritionBasis.per100g,
    this.macrosPer100,
    this.servingSize,
    this.quantity,
    this.unit,
    String? store,
    this.status = ShoppingItemStatus.toBuy,
    this.addedToPantryAt,
    required this.createdAt,
    required this.updatedAt,
  }) : store = _clean(store) {
    if (name.trim().isEmpty) throw ArgumentError('Article sans nom.');
    if ((foodId == null) != (macrosPer100 == null)) {
      throw ArgumentError('Aliment et valeurs nutritionnelles vont ensemble.');
    }
    final q = quantity;
    if (q != null && !(q.isFinite && q > 0)) {
      throw ArgumentError.value(q, 'quantity');
    }
    if ((q == null) != (unit == null)) {
      throw ArgumentError('Quantité et unité vont ensemble.');
    }
    final size = servingSize;
    if (size != null && !(size.isFinite && size > 0)) {
      throw ArgumentError.value(size, 'servingSize');
    }
    if (foodId != null && unit != null) {
      final valid = switch (unit!) {
        QuantityUnit.serving => size != null,
        QuantityUnit.gram => nutritionBasis == NutritionBasis.per100g,
        QuantityUnit.milliliter => nutritionBasis == NutritionBasis.per100ml,
      };
      if (!valid) {
        throw ArgumentError('Unité $unit incompatible avec $nutritionBasis.');
      }
    }
    if (addedToPantryAt != null && status != ShoppingItemStatus.purchased) {
      throw ArgumentError('Seul un article acheté peut être rangé.');
    }
  }

  final String id;
  final String shoppingListId;

  /// Aliment Makros, null pour un article libre.
  final String? foodId;

  /// Nom affiché, gardé même si [foodId] est renseigné.
  final String name;

  /// Copie figée de l'aliment (null pour un article libre).
  final NutritionBasis nutritionBasis;
  final Macros? macrosPer100;
  final double? servingSize;

  /// Quantité souhaitée, facultative, dans [unit].
  final double? quantity;
  final QuantityUnit? unit;

  /// Magasin (libellé libre).
  final String? store;

  final ShoppingItemStatus status;

  /// Ajouté au garde-manger par « ranger les courses » ; évite de compter
  /// deux fois le même achat.
  final DateTime? addedToPantryAt;

  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isFood => foodId != null;

  /// Acheté, relié à un aliment et pas encore rangé.
  bool get readyForPantry =>
      status == ShoppingItemStatus.purchased &&
      foodId != null &&
      addedToPantryAt == null;

  ShoppingItem copyWith({
    ShoppingItemStatus? status,
    DateTime? addedToPantryAt,
    bool clearAddedToPantry = false,
    required DateTime updatedAt,
  }) => ShoppingItem(
    id: id,
    shoppingListId: shoppingListId,
    foodId: foodId,
    name: name,
    nutritionBasis: nutritionBasis,
    macrosPer100: macrosPer100,
    servingSize: servingSize,
    quantity: quantity,
    unit: unit,
    store: store,
    status: status ?? this.status,
    addedToPantryAt: clearAddedToPantry
        ? null
        : addedToPantryAt ?? this.addedToPantryAt,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  static String? _clean(String? value) {
    final text = value?.trim();
    return text == null || text.isEmpty ? null : text;
  }
}
