/// Accès distant minimal dont le moteur de synchronisation a besoin.
///
/// Implémentations : Supabase (production) et un faux en mémoire (tests).
/// Les lignes sont des maps JSON aux noms de colonnes SQL (snake_case) ;
/// chaque ligne distante porte `user_id` et `server_updated_at`.
abstract interface class RemoteStore {
  /// Écrit (insère ou remplace) des lignes de [table].
  Future<void> upsert(String table, List<Map<String, Object?>> rows);

  /// Lignes de [table] modifiées côté serveur strictement après [cursor]
  /// (toutes si null), triées par `server_updated_at` croissant.
  Future<List<Map<String, Object?>>> changesSince(
    String table,
    DateTime? cursor,
  );
}
