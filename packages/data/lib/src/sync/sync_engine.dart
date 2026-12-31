import 'package:drift/drift.dart';
import 'package:makros_models/models.dart';

import '../database/makros_database.dart';
import '../repositories/consent_repository.dart';
import '../repositories/repository_support.dart';
import 'remote_store.dart';

/// Bilan d'une synchronisation.
/// Synchronisation refusée : la politique de confidentialité (version
/// actuelle) n'a pas été acceptée. Les données reçues restent en local.
class PrivacyPolicyNotAcceptedException implements Exception {
  const PrivacyPolicyNotAcceptedException();

  @override
  String toString() =>
      'PrivacyPolicyNotAcceptedException: politique de confidentialité '
      'non acceptée.';
}

class SyncReport {
  final int pulled;
  final int pushed;
  const SyncReport({required this.pulled, required this.pushed});

  @override
  String toString() => 'SyncReport(pulled: $pulled, pushed: $pushed)';
}

/// Synchronisation bidirectionnelle de la base locale avec un [RemoteStore].
///
/// - Générique : s'appuie sur les métadonnées des tables Drift.
/// - Tirer puis pousser. Dernière écriture gagnante selon `updated_at`
///   (puis `version`), sauf les marqueurs d'atteinte des objectifs, qui sont
///   monotones : une synchronisation ne remet jamais un « atteint » à faux
///   et conserve la date d'atteinte la plus ancienne.
/// - Un appareil = un utilisateur connecté : toutes les lignes poussées
///   reçoivent son `user_id`. Le cache Open Food Facts (foods sans user_id)
///   n'est jamais poussé.
/// - Une ligne reçue peut être renvoyée telle quelle au push suivant :
///   sans effet (écriture idempotente), au prix d'un peu de trafic.
class SyncEngine {
  SyncEngine(
    this._db,
    this._remote, {
    required this.userId,
    Clock clock = systemClock,
  }) : _clock = clock;

  final MakrosDatabase _db;
  final RemoteStore _remote;
  final String userId;
  final Clock _clock;

  /// Marge de relecture : l'heure serveur est celle du début de
  /// l'écriture, et une écriture plus ancienne peut être validée après une
  /// plus récente déjà reçue. Les lignes de la marge sont réappliquées
  /// (sans effet, dernière écriture gagnante) et ne sont pas comptées.
  static const pullOverlap = Duration(minutes: 2);

  static const _goalsTable = 'user_goals';

  /// Contraintes d'unicité en plus de la clé primaire.
  static const _uniqueKeys = {
    'week_plans': ['user_id', 'week_start'],
    'planned_days': ['week_plan_id', 'date'],
  };
  static const _remoteOnlyColumns = {'server_updated_at'};
  static const _markers = [
    ('target_weight_achieved', 'target_weight_achieved_at'),
    (
      'target_body_fat_percentage_achieved',
      'target_body_fat_percentage_achieved_at',
    ),
  ];

  Future<SyncReport> sync() async {
    var pulled = 0;
    var pushed = 0;
    for (final table in _db.syncedTables) {
      pulled += await _pull(table);
    }
    // Rien n'est envoyé sans accord sur la politique de confidentialité
    // (version actuelle). La réception passe d'abord : sur un nouvel
    // appareil, elle ramène l'accord donné ailleurs.
    final consent = await ConsentRepository(
      _db,
    ).consent(userId, ConsentKind.privacyPolicy);
    if (consent == null || !consent.isCurrent) {
      throw const PrivacyPolicyNotAcceptedException();
    }
    for (final table in _db.syncedTables) {
      pushed += await _push(table);
    }
    return SyncReport(pulled: pulled, pushed: pushed);
  }

  /// Rattache les données saisies hors connexion ([fromUserId], identifiant
  /// local) au compte [userId], et les marque pour envoi.
  ///
  /// Si le compte a déjà la même donnée (profil, accord, réglage, cible du
  /// jour…), la plus récente est gardée. Une semaine déjà planifiée sur le
  /// compte est conservée : celle saisie hors connexion est abandonnée.
  Future<void> adoptLocalData(String fromUserId) => _db.transaction(() async {
    if (fromUserId == userId) return;
    for (final table in _db.syncedTables) {
      if (!_hasColumn(table, 'user_id')) continue;
      await _resolveAdoption(table, fromUserId);
      await _db.customUpdate(
        'UPDATE ${table.actualTableName} SET user_id = ?, updated_at = ?, '
        'version = version + 1 WHERE user_id = ?',
        variables: [
          Variable.withString(userId),
          Variable.withString(_now()),
          Variable.withString(fromUserId),
        ],
        updates: {table},
      );
    }
  });

  Future<void> _resolveAdoption(
    TableInfo<Table, Object?> table,
    String fromUserId,
  ) async {
    final name = table.actualTableName;
    if (name == 'week_plans') {
      final twins = await _db
          .customSelect(
            'SELECT id FROM week_plans WHERE user_id = ? AND week_start IN '
            '(SELECT week_start FROM week_plans WHERE user_id = ?)',
            variables: [
              Variable.withString(fromUserId),
              Variable.withString(userId),
            ],
          )
          .get();
      for (final row in twins) {
        await _dropPlanning(name, row.data['id']! as String);
      }
      return;
    }
    final keys = [for (final c in table.$primaryKey) c.name];
    if (!keys.remove('user_id')) return;
    Future<void> drop(String loser, String winner, {bool older = false}) =>
        _db.customUpdate(
          'DELETE FROM $name WHERE user_id = ? AND EXISTS ('
          'SELECT 1 FROM $name AS o WHERE o.user_id = ?'
          '${keys.map((k) => ' AND o.$k = $name.$k').join()}'
          '${older ? ' AND o.updated_at > $name.updated_at' : ''})',
          variables: [Variable.withString(loser), Variable.withString(winner)],
          updates: {table},
          updateKind: UpdateKind.delete,
        );
    await drop(userId, fromUserId, older: true);
    await drop(fromUserId, userId);
  }

  /// Retire de la base locale une semaine ou une journée et ce qu'elle
  /// contient. Réservé aux lignes jamais envoyées.
  Future<void> _dropPlanning(String table, String id) async {
    const days = 'SELECT id FROM planned_days WHERE week_plan_id = ?';
    final statements = table == 'week_plans'
        ? const [
            'DELETE FROM planned_sessions WHERE planned_day_id IN ($days)',
            'DELETE FROM planned_days WHERE week_plan_id = ?',
            'DELETE FROM week_plans WHERE id = ?',
          ]
        : const [
            'DELETE FROM planned_sessions WHERE planned_day_id = ?',
            'DELETE FROM planned_days WHERE id = ?',
          ];
    for (final sql in statements) {
      await _db.customUpdate(
        sql,
        variables: [Variable.withString(id)],
        updates: {_db.weekPlans, _db.plannedDays, _db.plannedSessions},
        updateKind: UpdateKind.delete,
      );
    }
  }

  /// Même semaine ou même jour créé sur deux appareils, sous deux
  /// identifiants : celui du serveur est gardé, car il est unique là-bas
  /// aussi. Sans cela, la synchronisation resterait bloquée.
  Future<void> _dropLocalTwin(
    String table,
    Map<String, Object?> incoming,
  ) async {
    final unique = _uniqueKeys[table];
    if (unique == null) return;
    final twin = await _db
        .customSelect(
          'SELECT id FROM $table WHERE '
          '${unique.map((k) => '$k = ?').join(' AND ')} AND id <> ?',
          variables: [
            for (final k in [...unique, 'id']) Variable(incoming[k]),
          ],
        )
        .getSingleOrNull();
    if (twin != null) await _dropPlanning(table, twin.data['id']! as String);
  }

  // ---------------------------------------------------------------- pull

  Future<int> _pull(TableInfo<Table, Object?> table) async {
    final name = table.actualTableName;
    final cursor = await _cursor(name);
    final since = cursor?.pulledCursor;
    final rows = await _remote.changesSince(name, since?.subtract(pullOverlap));
    if (rows.isEmpty) return 0;
    DateTime? latest = since;
    var fresh = 0;
    await _db.transaction(() async {
      for (final remote in rows) {
        final serverAt = _parseTimestamp(remote['server_updated_at']);
        if (since == null || serverAt == null || serverAt.isAfter(since)) {
          fresh++;
        }
        if (serverAt != null && (latest == null || serverAt.isAfter(latest!))) {
          latest = serverAt;
        }
        await _applyRemote(table, _toLocal(table, remote));
      }
      await _saveCursor(name, pulledCursor: latest);
    });
    return fresh;
  }

  Future<void> _applyRemote(
    TableInfo<Table, Object?> table,
    Map<String, Object?> incoming,
  ) async {
    final local = await _localRow(table, incoming);
    if (local == null) {
      await _dropLocalTwin(table.actualTableName, incoming);
      await _upsertLocal(table, incoming);
      return;
    }
    final remoteWins = _remoteWins(local, incoming);
    if (table.actualTableName != _goalsTable) {
      if (remoteWins) await _upsertLocal(table, incoming);
      return;
    }
    // Objectifs : la version gagnante reçoit les marqueurs fusionnés.
    final merged = _mergeGoalMarkers(local, incoming);
    final winner = remoteWins ? incoming : local;
    if (_sameMarkers(merged, winner) && !remoteWins) return;
    final needsPushBack = !_sameMarkers(merged, incoming);
    await _upsertLocal(table, {
      ...winner,
      ...merged,
      if (needsPushBack) 'updated_at': _now(),
    });
  }

  bool _remoteWins(Map<String, Object?> local, Map<String, Object?> remote) {
    final l = _parseTimestamp(local['updated_at'])!;
    final r = _parseTimestamp(remote['updated_at'])!;
    if (r.isAfter(l)) return true;
    if (r.isBefore(l)) return false;
    return (remote['version'] as int? ?? 0) >= (local['version'] as int? ?? 0);
  }

  // ---------------------------------------------------------------- push

  Future<int> _push(TableInfo<Table, Object?> table) async {
    final name = table.actualTableName;
    final startedAt = _clock().toUtc();
    final since = (await _cursor(name))?.pushedAt;
    final where = <String>[];
    final variables = <Variable<Object>>[];
    if (since != null) {
      where.add('updated_at > ?');
      variables.add(Variable.withString(since.toUtc().toIso8601String()));
    }
    // Cache Open Food Facts local : jamais poussé.
    if (name == 'foods') where.add('user_id IS NOT NULL');
    final sql =
        'SELECT * FROM $name'
        '${where.isEmpty ? '' : ' WHERE ${where.join(' AND ')}'}';
    final rows = await _db.customSelect(sql, variables: variables).get();
    if (rows.isNotEmpty) {
      await _remote.upsert(name, [
        for (final row in rows) _toRemote(table, row.data),
      ]);
    }
    await _saveCursor(name, pushedAt: startedAt);
    return rows.length;
  }

  // ------------------------------------------------------- conversions

  Map<String, Object?> _toRemote(
    TableInfo<Table, Object?> table,
    Map<String, Object?> local,
  ) => {
    for (final column in table.$columns)
      column.name: switch (column.type) {
        DriftSqlType.bool when local[column.name] is int =>
          local[column.name] != 0,
        _ => local[column.name],
      },
    'user_id': userId,
  };

  Map<String, Object?> _toLocal(
    TableInfo<Table, Object?> table,
    Map<String, Object?> remote,
  ) => {
    for (final column in table.$columns)
      if (remote.containsKey(column.name) &&
          !_remoteOnlyColumns.contains(column.name))
        column.name: switch (remote[column.name]) {
          bool b => b ? 1 : 0,
          // Format unique (ISO UTC de Dart) : les comparaisons de texte en
          // SQL restent chronologiques.
          final value? when column.type == DriftSqlType.dateTime =>
            _parseTimestamp(value)!.toIso8601String(),
          final value => value,
        },
  };

  Future<Map<String, Object?>?> _localRow(
    TableInfo<Table, Object?> table,
    Map<String, Object?> row,
  ) async {
    final keys = [for (final c in table.$primaryKey) c.name];
    final result = await _db
        .customSelect(
          'SELECT * FROM ${table.actualTableName} WHERE '
          '${keys.map((k) => '$k = ?').join(' AND ')}',
          variables: [for (final k in keys) Variable(row[k])],
        )
        .getSingleOrNull();
    return result?.data;
  }

  Future<void> _upsertLocal(
    TableInfo<Table, Object?> table,
    Map<String, Object?> row,
  ) async {
    final columns = row.keys.toList();
    final keys = [for (final c in table.$primaryKey) c.name];
    final updates = columns
        .where((c) => !keys.contains(c))
        .map((c) => '$c = excluded.$c')
        .join(', ');
    await _db.customInsert(
      'INSERT INTO ${table.actualTableName} (${columns.join(', ')}) '
      'VALUES (${List.filled(columns.length, '?').join(', ')}) '
      'ON CONFLICT (${keys.join(', ')}) DO UPDATE SET $updates',
      variables: [for (final c in columns) Variable(row[c])],
      updates: {table},
    );
  }

  // ----------------------------------------------- marqueurs monotones

  Map<String, Object?> _mergeGoalMarkers(
    Map<String, Object?> a,
    Map<String, Object?> b,
  ) {
    final out = <String, Object?>{};
    for (final (flag, date) in _markers) {
      final achieved = _truthy(a[flag]) || _truthy(b[flag]);
      final dates = [a[date], b[date]].whereType<String>().toList()..sort();
      out[flag] = achieved ? 1 : 0;
      out[date] = achieved && dates.isNotEmpty ? dates.first : null;
    }
    return out;
  }

  bool _sameMarkers(Map<String, Object?> a, Map<String, Object?> b) {
    for (final (flag, date) in _markers) {
      if (_truthy(a[flag]) != _truthy(b[flag]) || a[date] != b[date]) {
        return false;
      }
    }
    return true;
  }

  static bool _truthy(Object? v) => v == true || v == 1;

  static bool _hasColumn(TableInfo<Table, Object?> table, String name) =>
      table.$columns.any((c) => c.name == name);

  // ------------------------------------------------------------ curseurs

  Future<SyncCursorRow?> _cursor(String table) => (_db.select(
    _db.syncCursors,
  )..where((c) => c.tableName_.equals(table))).getSingleOrNull();

  Future<void> _saveCursor(
    String table, {
    DateTime? pushedAt,
    DateTime? pulledCursor,
  }) async {
    final existing = await _cursor(table);
    await _db
        .into(_db.syncCursors)
        .insertOnConflictUpdate(
          SyncCursorsCompanion.insert(
            tableName_: table,
            pushedAt: Value(pushedAt ?? existing?.pushedAt),
            pulledCursor: Value(pulledCursor ?? existing?.pulledCursor),
          ),
        );
  }

  String _now() => _clock().toUtc().toIso8601String();

  static DateTime? _parseTimestamp(Object? value) => switch (value) {
    null => null,
    DateTime d => d.toUtc(),
    String s => DateTime.parse(s).toUtc(),
    _ => throw FormatException('Horodatage invalide : $value'),
  };
}
