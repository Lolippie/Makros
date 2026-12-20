import '../database/makros_database.dart';
import '../privacy/privacy_service.dart';
import 'remote_store.dart';

/// Serveur simulé en mémoire, pour les tests (moteur de synchro, app).
///
/// Reproduit les comportements de Supabase utiles au moteur : RLS (un
/// utilisateur n'écrit et ne lit que ses lignes) et `server_updated_at`
/// strictement croissant posé à chaque écriture.
class InMemoryRemoteStore implements RemoteStore, AccountRemote {
  InMemoryRemoteStore(this._primaryKeys, {DateTime? serverStart})
    : _serverClock = serverStart ?? DateTime.utc(2026, 1, 1);

  /// Clés primaires lues depuis le schéma local (même structure).
  factory InMemoryRemoteStore.forDatabase(MakrosDatabase db) =>
      InMemoryRemoteStore({
        for (final t in db.syncedTables)
          t.actualTableName: [for (final c in t.$primaryKey) c.name],
      });

  final Map<String, List<String>> _primaryKeys;
  final Map<String, Map<String, Map<String, Object?>>> _tables = {};
  DateTime _serverClock;

  /// Utilisateur authentifié côté « serveur » (auth.uid()).
  String? currentUserId;

  /// Lignes stockées (lecture directe, pour les assertions de test).
  List<Map<String, Object?>> rows(String table) => [...?_tables[table]?.values];

  @override
  Future<void> upsert(String table, List<Map<String, Object?>> rows) async {
    final keys = _primaryKeys[table];
    if (keys == null) throw ArgumentError('Table inconnue : $table');
    for (final row in rows) {
      if (currentUserId == null || row['user_id'] != currentUserId) {
        throw StateError('RLS : écriture refusée sur $table.');
      }
      _serverClock = _serverClock.add(const Duration(milliseconds: 1));
      final key = keys.map((k) => '${row[k]}').join('|');
      (_tables[table] ??= {})[key] = {
        ...row,
        'server_updated_at': _serverClock.toIso8601String(),
      };
    }
  }

  @override
  Future<List<Map<String, Object?>>> changesSince(
    String table,
    DateTime? cursor,
  ) async {
    final visible = rows(table).where(
      (r) =>
          currentUserId != null &&
          r['user_id'] == currentUserId &&
          (cursor == null ||
              DateTime.parse(
                r['server_updated_at']! as String,
              ).isAfter(cursor)),
    );
    return visible.toList()..sort(
      (a, b) => (a['server_updated_at']! as String).compareTo(
        b['server_updated_at']! as String,
      ),
    );
  }

  /// Imite `delete_my_account` : supprime les lignes de l'utilisateur
  /// connecté (cascade sur le compte) et ferme la session.
  @override
  Future<void> deleteAccount() async {
    final uid = currentUserId;
    if (uid == null) throw StateError('Aucun utilisateur connecté.');
    for (final table in _tables.values) {
      table.removeWhere((_, row) => row['user_id'] == uid);
    }
    currentUserId = null;
  }
}
