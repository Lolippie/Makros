import 'package:drift/drift.dart';
import 'package:makros_models/models.dart';

import '../database/makros_database.dart';
import 'pantry_repository.dart';
import 'repository_support.dart';

/// Listes de courses (SHOP-01/02) et « ranger les courses ».
class ShoppingRepository {
  ShoppingRepository(this._db, {Clock clock = systemClock})
    : _clock = clock,
      _pantry = PantryRepository(_db, clock: clock);

  final MakrosDatabase _db;
  final Clock _clock;
  final PantryRepository _pantry;

  /// Crée ou remplace une liste et ses articles ; un article retiré de la
  /// liste est supprimé.
  Future<void> saveList(ShoppingList list) => _db.transaction(() async {
    final now = _clock();
    final existing = await _listRow(list.id);
    if (existing != null && existing.userId != list.userId) {
      throw ArgumentError('La liste ${list.id} appartient à un autre profil.');
    }
    await _db
        .into(_db.shoppingLists)
        .insertOnConflictUpdate(
          ShoppingListsCompanion.insert(
            id: list.id,
            userId: list.userId,
            name: list.name.trim(),
            description: Value(list.description),
            fromDate: Value(list.fromDate),
            toDate: Value(list.toDate),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            deletedAt: const Value(null),
            version: Value((existing?.version ?? 0) + 1),
          ),
        );

    final ids = {for (final i in list.items) i.id};
    await (_db.update(_db.shoppingItems)..where(
          (i) =>
              i.shoppingListId.equals(list.id) &
              i.id.isNotIn(ids) &
              i.deletedAt.isNull(),
        ))
        .write(_itemDeletion(now));

    for (final (position, item) in list.items.indexed) {
      final previous = await _itemRow(item.id);
      if (previous != null && previous.shoppingListId != list.id) {
        throw ArgumentError('Article ${item.id} d’une autre liste.');
      }
      final m = item.macrosPer100;
      await _db
          .into(_db.shoppingItems)
          .insertOnConflictUpdate(
            ShoppingItemsCompanion.insert(
              id: item.id,
              shoppingListId: list.id,
              position: position,
              foodId: Value(item.foodId),
              name: item.name.trim(),
              nutritionBasis: item.nutritionBasis,
              calories: Value(m?.calories),
              protein: Value(m?.protein),
              carbohydrates: Value(m?.carbohydrates),
              fat: Value(m?.fat),
              fiber: Value(m?.fiber),
              servingSize: Value(item.servingSize),
              quantity: Value(item.quantity),
              unit: Value(item.unit),
              store: Value(item.store),
              status: item.status,
              addedToPantryAt: Value(item.addedToPantryAt),
              createdAt: previous?.createdAt ?? now,
              updatedAt: now,
              deletedAt: const Value(null),
              version: Value((previous?.version ?? 0) + 1),
            ),
          );
    }
  });

  /// Listes actives, les plus récentes d'abord.
  Future<List<ShoppingList>> lists(String userId) =>
      _load((l) => l.userId.equals(userId) & l.deletedAt.isNull());

  Future<ShoppingList?> list(String userId, String listId) async {
    final found = await _load(
      (l) =>
          l.id.equals(listId) & l.userId.equals(userId) & l.deletedAt.isNull(),
    );
    return found.isEmpty ? null : found.single;
  }

  Future<List<ShoppingList>> _load(
    Expression<bool> Function($ShoppingListsTable l) filter,
  ) async {
    final rows =
        await (_db.select(_db.shoppingLists)
              ..where(filter)
              ..orderBy([
                (l) => OrderingTerm(
                  expression: l.createdAt,
                  mode: OrderingMode.desc,
                ),
              ]))
            .get();
    if (rows.isEmpty) return const [];
    final items =
        await (_db.select(_db.shoppingItems)
              ..where(
                (i) =>
                    i.shoppingListId.isIn(rows.map((r) => r.id)) &
                    i.deletedAt.isNull(),
              )
              ..orderBy([(i) => OrderingTerm(expression: i.position)]))
            .get();
    final byList = <String, List<ShoppingItem>>{};
    for (final row in items) {
      byList.putIfAbsent(row.shoppingListId, () => []).add(_toItem(row));
    }
    return [for (final row in rows) _toList(row, byList[row.id] ?? const [])];
  }

  /// Change le statut d'un article. Un article déjà rangé au garde-manger
  /// reste « acheté » : le garde-manger se corrige directement.
  Future<void> setStatus(String itemId, ShoppingItemStatus status) =>
      _db.transaction(() async {
        final row = await _itemRow(itemId);
        if (row == null || row.deletedAt != null) {
          throw StateError('Article $itemId introuvable.');
        }
        if (row.status == status) return;
        if (row.addedToPantryAt != null) {
          throw StateError('Article $itemId déjà rangé au garde-manger.');
        }
        await (_db.update(
          _db.shoppingItems,
        )..where((i) => i.id.equals(itemId))).write(
          ShoppingItemsCompanion.custom(
            status: Variable(status.name),
            updatedAt: Constant(_clock()),
            version: _db.shoppingItems.version + const Constant(1),
          ),
        );
      });

  /// « Ranger les courses » : enregistre [pantry] (calculé par
  /// `putAwayPurchases` du domaine) et marque [itemIds] comme rangés, dans
  /// une transaction. Refuse un article qui n'est plus prêt à ranger
  /// (rangé entre-temps, statut changé) : recalculer et réessayer.
  Future<void> recordPutAway({
    required List<String> itemIds,
    required List<PantryItem> pantry,
  }) => _db.transaction(() async {
    final now = _clock();
    for (final id in itemIds) {
      final row = await _itemRow(id);
      final ready =
          row != null &&
          row.deletedAt == null &&
          row.status == ShoppingItemStatus.purchased &&
          row.foodId != null &&
          row.addedToPantryAt == null;
      if (!ready) throw StateError('Article $id pas prêt à ranger.');
    }
    for (final item in pantry) {
      await _pantry.setItem(item);
    }
    await (_db.update(
      _db.shoppingItems,
    )..where((i) => i.id.isIn(itemIds))).write(
      ShoppingItemsCompanion.custom(
        addedToPantryAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.shoppingItems.version + const Constant(1),
      ),
    );
  });

  /// Suppression logique d'une liste et de ses articles.
  Future<void> deleteList(String listId) => _db.transaction(() async {
    final now = _clock();
    await (_db.update(
      _db.shoppingLists,
    )..where((l) => l.id.equals(listId) & l.deletedAt.isNull())).write(
      ShoppingListsCompanion.custom(
        deletedAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.shoppingLists.version + const Constant(1),
      ),
    );
    await (_db.update(
          _db.shoppingItems,
        )..where((i) => i.shoppingListId.equals(listId) & i.deletedAt.isNull()))
        .write(_itemDeletion(now));
  });

  Future<ShoppingListRow?> _listRow(String id) => (_db.select(
    _db.shoppingLists,
  )..where((l) => l.id.equals(id))).getSingleOrNull();

  Future<ShoppingItemRow?> _itemRow(String id) => (_db.select(
    _db.shoppingItems,
  )..where((i) => i.id.equals(id))).getSingleOrNull();

  Insertable<ShoppingItemRow> _itemDeletion(DateTime now) =>
      ShoppingItemsCompanion.custom(
        deletedAt: Constant(now),
        updatedAt: Constant(now),
        version: _db.shoppingItems.version + const Constant(1),
      );

  static ShoppingList _toList(ShoppingListRow row, List<ShoppingItem> items) =>
      ShoppingList(
        id: row.id,
        userId: row.userId,
        name: row.name,
        description: row.description,
        fromDate: row.fromDate,
        toDate: row.toDate,
        items: List.unmodifiable(items),
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
      );

  static ShoppingItem _toItem(ShoppingItemRow row) => ShoppingItem(
    id: row.id,
    shoppingListId: row.shoppingListId,
    foodId: row.foodId,
    name: row.name,
    nutritionBasis: row.nutritionBasis,
    macrosPer100: row.foodId == null
        ? null
        : Macros(
            calories: row.calories!,
            protein: row.protein!,
            carbohydrates: row.carbohydrates!,
            fat: row.fat!,
            fiber: row.fiber,
          ),
    servingSize: row.servingSize,
    quantity: row.quantity,
    unit: row.unit,
    store: row.store,
    status: row.status,
    addedToPantryAt: row.addedToPantryAt,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
  );
}
