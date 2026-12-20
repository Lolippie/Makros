import 'package:makros_core/makros_core.dart';

import 'shopping_item.dart';
import 'shopping_item_status.dart';

/// Liste de courses (SHOP-01). Une liste générée garde la période des repas
/// prévus dont elle vient ([fromDate]–[toDate]) ; une liste manuelle n'en a
/// pas.
class ShoppingList {
  ShoppingList({
    required this.id,
    required this.userId,
    required this.name,
    this.description,
    DateTime? fromDate,
    DateTime? toDate,
    this.items = const [],
    required this.createdAt,
    required this.updatedAt,
  }) : fromDate = fromDate == null ? null : civilDay(fromDate),
       toDate = toDate == null ? null : civilDay(toDate) {
    if (name.trim().isEmpty) throw ArgumentError('Liste sans nom.');
    if ((this.fromDate == null) != (this.toDate == null)) {
      throw ArgumentError('Période incomplète.');
    }
    if (this.fromDate != null && this.toDate!.isBefore(this.fromDate!)) {
      throw ArgumentError('Période inversée.');
    }
    final ids = <String>{};
    for (final item in items) {
      if (item.shoppingListId != id) {
        throw ArgumentError('Article ${item.id} d’une autre liste.');
      }
      if (!ids.add(item.id)) throw ArgumentError('Article en double.');
    }
  }

  final String id;
  final String userId;

  final String name;
  final String? description;

  /// Période des repas prévus (jours civils inclus), null si manuelle.
  final DateTime? fromDate;
  final DateTime? toDate;

  final List<ShoppingItem> items;

  final DateTime createdAt;
  final DateTime updatedAt;

  int get totalItems => items.length;

  int get purchasedItems =>
      items.where((item) => item.status == ShoppingItemStatus.purchased).length;

  int get remainingItems =>
      items.where((item) => item.status == ShoppingItemStatus.toBuy).length;

  /// Progression en pourcentage, hors articles annulés.
  double get completionPercentage {
    final counted = items
        .where((item) => item.status != ShoppingItemStatus.cancelled)
        .length;
    if (counted == 0) return 0;
    return purchasedItems / counted * 100;
  }
}
