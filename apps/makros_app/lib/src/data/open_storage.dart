import 'dart:io';

import 'package:drift/native.dart';
import 'package:makros_data/makros_data.dart';
import 'package:path_provider/path_provider.dart';

import 'app_storage.dart';

/// Ouvre la base du téléphone. Son propriétaire est rangé à côté d'elle :
/// identifiant sur la première ligne, statut sur la seconde.
Future<AppStorage?> openAppStorage() async {
  final dir = await getApplicationSupportDirectory();
  await dir.create(recursive: true);
  final file = File('${dir.path}/local_user_id');

  Future<void> save(Owner owner) async {
    // Écrit à côté puis renomme : jamais de fichier à moitié écrit.
    final next = File('${file.path}.tmp');
    await next.writeAsString('${owner.id}\n${owner.status.name}', flush: true);
    await next.rename(file.path);
  }

  final lines = await file.exists() ? await file.readAsLines() : <String>[];
  final id = lines.isEmpty ? '' : lines.first.trim();
  final Owner owner;
  if (id.isEmpty) {
    owner = Owner(newUuid(), OwnerStatus.undecided);
    await save(owner);
  } else {
    owner = Owner(
      id,
      OwnerStatus.values.asNameMap()[lines.elementAtOrNull(1)?.trim()] ??
          OwnerStatus.undecided,
    );
  }
  return AppStorage(
    database: MakrosDatabase(
      NativeDatabase.createInBackground(File('${dir.path}/makros.sqlite')),
    ),
    owner: owner,
    saveOwner: save,
  );
}
