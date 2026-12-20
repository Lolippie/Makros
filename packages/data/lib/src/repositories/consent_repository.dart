import 'package:drift/drift.dart';
import 'package:makros_models/models.dart';

import '../database/makros_database.dart';
import 'repository_support.dart';

/// Accords datés et versionnés de l'utilisateur (avertissement médical).
class ConsentRepository {
  ConsentRepository(this._db, {Clock clock = systemClock}) : _clock = clock;

  final MakrosDatabase _db;
  final Clock _clock;

  /// Enregistre l'accord ; remplace l'accord précédent du même texte.
  Future<void> record(Consent consent) => _db.transaction(() async {
    final now = _clock();
    final existing = await _row(consent.userId, consent.kind);
    await _db
        .into(_db.userConsents)
        .insertOnConflictUpdate(
          UserConsentsCompanion.insert(
            userId: consent.userId,
            kind: consent.kind,
            textVersion: consent.textVersion,
            acceptedAt: consent.acceptedAt,
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            deletedAt: const Value(null),
            version: Value((existing?.version ?? 0) + 1),
          ),
        );
  });

  /// Accord actif de [userId] pour [kind], ou null.
  Future<Consent?> consent(String userId, ConsentKind kind) async {
    final row = await _row(userId, kind);
    if (row == null || row.deletedAt != null) return null;
    return Consent(
      userId: row.userId,
      kind: row.kind,
      textVersion: row.textVersion,
      acceptedAt: row.acceptedAt,
    );
  }

  Future<UserConsentRow?> _row(String userId, ConsentKind kind) =>
      (_db.select(_db.userConsents)
            ..where((c) => c.userId.equals(userId) & c.kind.equalsValue(kind)))
          .getSingleOrNull();
}
