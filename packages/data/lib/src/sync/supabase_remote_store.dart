import 'package:supabase/supabase.dart';

import '../database/makros_database.dart';
import 'remote_store.dart';

/// [RemoteStore] adossé à Supabase (PostgREST). La sécurité repose sur la
/// RLS côté serveur (supabase/migrations) : le client n'utilise que la clé
/// publique « anon » et la session de l'utilisateur connecté.
class SupabaseRemoteStore implements RemoteStore {
  SupabaseRemoteStore(this._client, this._primaryKeys, {this.pageSize = 500});

  factory SupabaseRemoteStore.forDatabase(
    SupabaseClient client,
    MakrosDatabase db, {
    int pageSize = 500,
  }) => SupabaseRemoteStore(client, {
    for (final t in db.syncedTables)
      t.actualTableName: [for (final c in t.$primaryKey) c.name],
  }, pageSize: pageSize);

  final SupabaseClient _client;
  final Map<String, List<String>> _primaryKeys;

  /// PostgREST limite le nombre de lignes par réponse : lecture paginée.
  final int pageSize;

  @override
  Future<void> upsert(String table, List<Map<String, Object?>> rows) async {
    final keys = _primaryKeys[table];
    if (keys == null) throw ArgumentError('Table inconnue : $table');
    for (var i = 0; i < rows.length; i += pageSize) {
      final end = i + pageSize < rows.length ? i + pageSize : rows.length;
      await _client
          .from(table)
          .upsert(rows.sublist(i, end), onConflict: keys.join(','));
    }
  }

  @override
  Future<List<Map<String, Object?>>> changesSince(
    String table,
    DateTime? cursor,
  ) async {
    final keys = _primaryKeys[table];
    if (keys == null) throw ArgumentError('Table inconnue : $table');
    final all = <Map<String, Object?>>[];
    for (var from = 0; ; from += pageSize) {
      var query = _client.from(table).select();
      if (cursor != null) {
        query = query.gt('server_updated_at', cursor.toUtc().toIso8601String());
      }
      // Tri total (heure serveur puis clé primaire) : les lignes écrites
      // dans un même lot ont la même heure, et sans départage une ligne
      // pourrait être sautée entre deux pages.
      var ordered = query.order('server_updated_at', ascending: true);
      for (final key in keys) {
        ordered = ordered.order(key, ascending: true);
      }
      final page = await ordered.range(from, from + pageSize - 1);
      all.addAll(page.cast<Map<String, Object?>>());
      if (page.length < pageSize) return all;
    }
  }
}
