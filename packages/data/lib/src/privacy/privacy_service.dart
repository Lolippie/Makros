import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:supabase/supabase.dart';

import '../database/makros_database.dart';
import '../repositories/repository_support.dart';

/// Suppression du compte côté serveur.
abstract interface class AccountRemote {
  /// Supprime le compte de l'utilisateur connecté et toutes ses données
  /// distantes, puis ferme la session.
  Future<void> deleteAccount();
}

/// [AccountRemote] Supabase : appelle la fonction SQL `delete_my_account`
/// (security definer, limitée à `auth.uid()`). Aucune clé service_role.
class SupabaseAccountRemote implements AccountRemote {
  SupabaseAccountRemote(this._client);

  final SupabaseClient _client;

  @override
  Future<void> deleteAccount() async {
    await _client.rpc<void>('delete_my_account');
    // Le compte n'existe plus : gotrue ignore les 403/404 de la déconnexion.
    await _client.auth.signOut();
  }
}

/// La suppression distante a échoué : aucune donnée locale n'a été effacée.
class AccountDeletionException implements Exception {
  AccountDeletionException(this.cause);

  final Object cause;

  @override
  String toString() => 'Suppression du compte impossible : $cause';
}

/// Droits RGPD (F12) : export des données et suppression.
///
/// Décisions du 20 décembre 2026 :
/// - export JSON unique et versionné, données actives seulement (ni lignes
///   supprimées, ni cache Open Food Facts, qui n'est pas personnel) ;
/// - suppression du compte par la fonction SQL `delete_my_account`, puis
///   effacement complet de la base locale (état d'une première installation).
class PrivacyService {
  PrivacyService(this._db, {Clock clock = systemClock}) : _clock = clock;

  final MakrosDatabase _db;
  final Clock _clock;

  static const exportFormat = 'makros-export';
  static const exportFormatVersion = 1;

  /// Colonnes techniques absentes de l'export.
  static const _technicalColumns = {'deleted_at', 'version'};

  /// Tables sans `user_id` : rattachées à l'utilisateur par leur parent
  /// (colonne de clé étrangère, table parente).
  static const _parents = {
    'nutrition_transitions': ('user_goal_id', 'user_goals'),
    'meal_items': ('meal_id', 'meals'),
    'recipe_ingredients': ('recipe_id', 'recipes'),
    'recipe_steps': ('recipe_id', 'recipes'),
    'planned_days': ('week_plan_id', 'week_plans'),
    'planned_sessions': ('planned_day_id', 'planned_days'),
    'planned_meal_items': ('planned_meal_id', 'planned_meals'),
    'shopping_items': ('shopping_list_id', 'shopping_lists'),
    'workout_sets': ('workout_id', 'workouts'),
  };

  /// Données actives de [userId], par table. Synchroniser avant l'export
  /// pour y inclure les données saisies sur un autre appareil.
  Future<Map<String, Object?>> exportData(String userId) async {
    final data = <String, Object?>{};
    for (final table in _db.syncedTables) {
      final name = table.actualTableName;
      final rows = await _db
          .customSelect(
            'SELECT * FROM $name WHERE ${_activeRowsOf(table)}',
            variables: [Variable.withString(userId)],
            readsFrom: {table},
          )
          .get();
      data[name] = [for (final row in rows) _exportRow(table, row.data)];
    }
    return {
      'format': exportFormat,
      'formatVersion': exportFormatVersion,
      'schemaVersion': _db.schemaVersion,
      'exportedAt': _clock().toUtc().toIso8601String(),
      'userId': userId,
      'data': data,
    };
  }

  /// [exportData] en JSON indenté, prêt à être enregistré ou partagé.
  Future<String> exportJson(String userId) async =>
      const JsonEncoder.withIndent('  ').convert(await exportData(userId));

  /// Efface toute la base locale, curseurs de synchro et cache Open Food
  /// Facts compris. Seule action utile sans compte.
  Future<void> wipeLocalData() => _db.transaction(() async {
    // Ordre inverse de déclaration : enfants avant parents.
    for (final table in _db.allTables.toList().reversed) {
      await _db.delete(table).go();
    }
  });

  /// Supprime le compte distant puis efface la base locale. Si la
  /// suppression distante échoue (réseau, session), rien n'est effacé.
  Future<void> deleteAccount(AccountRemote remote) async {
    try {
      await remote.deleteAccount();
    } catch (error) {
      throw AccountDeletionException(error);
    }
    await wipeLocalData();
  }

  /// Filtre SQL des lignes actives de l'utilisateur (un seul paramètre).
  String _activeRowsOf(TableInfo<Table, Object?> table) {
    final name = table.actualTableName;
    if (table.$columns.any((c) => c.name == 'user_id')) {
      return 'deleted_at IS NULL AND user_id = ?';
    }
    final parent = _parents[name];
    if (parent == null) {
      throw StateError(
        'Table $name : ni user_id ni parent connu pour l\'export.',
      );
    }
    final (foreignKey, parentName) = parent;
    final parentTable = _db.syncedTables.firstWhere(
      (t) => t.actualTableName == parentName,
    );
    return 'deleted_at IS NULL AND $foreignKey IN '
        '(SELECT id FROM $parentName WHERE ${_activeRowsOf(parentTable)})';
  }

  static Map<String, Object?> _exportRow(
    TableInfo<Table, Object?> table,
    Map<String, Object?> row,
  ) => {
    for (final column in table.$columns)
      if (!_technicalColumns.contains(column.name))
        column.name: switch (row[column.name]) {
          final int v when column.type == DriftSqlType.bool => v != 0,
          final v => v,
        },
  };
}
