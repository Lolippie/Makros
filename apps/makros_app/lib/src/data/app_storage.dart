import 'dart:math';

import 'package:makros_data/makros_data.dart';

/// À qui appartiennent les données de ce téléphone.
enum OwnerStatus {
  /// Le choix « compte ou non » n'a pas encore été fait.
  undecided,

  /// Sans compte.
  local,

  /// Rattachées à un compte, même si la session a expiré depuis.
  account,
}

class Owner {
  const Owner(this.id, this.status);

  final String id;
  final OwnerStatus status;
}

/// Base locale et propriétaire de ses données.
class AppStorage {
  const AppStorage({
    required this.database,
    required this.owner,
    required this.saveOwner,
  });

  final MakrosDatabase database;

  /// Lu au démarrage ; ensuite, voir `ownerProvider`.
  final Owner owner;
  final Future<void> Function(Owner owner) saveOwner;
}

final _random = Random.secure();

/// UUID v4 aléatoire.
String newUuid() {
  final bytes = List.generate(16, (_) => _random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')];
  return [
    hex.sublist(0, 4),
    hex.sublist(4, 6),
    hex.sublist(6, 8),
    hex.sublist(8, 10),
    hex.sublist(10),
  ].map((part) => part.join()).join('-');
}
