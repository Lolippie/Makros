import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:makros_data/makros_data.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import '../data/providers.dart';
import 'barcode_camera.dart';
import 'label_photo.dart' if (dart.library.js_interop) 'label_photo_web.dart';

final httpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

final openFoodFactsProvider = Provider(
  (ref) => OpenFoodFactsService(
    OpenFoodFactsClient(
      httpClient: ref.watch(httpClientProvider),
      // Contact public de l'app, demandé par Open Food Facts.
      userAgent: 'Makros/1.0 (support@makros.me)',
    ),
    ref.watch(foodRepositoryProvider),
  ),
);

/// Caméra qui signale chaque code-barres vu ; remplacée dans les tests.
final barcodeCameraProvider =
    Provider<Widget Function(ValueChanged<String> onCode)>(
      (ref) =>
          (onCode) => BarcodeCamera(onCode: onCode),
    );

/// Photo d'une étiquette ; null là où la lecture n'existe pas.
final labelPhotoProvider = Provider<Future<List<LabelText>?> Function()?>(
  (ref) => photographLabel,
);

String offErrorText(OpenFoodFactsException error) => switch (error.code) {
  OffErrorCode.network => 'Pas de connexion. Vérifie ton réseau et réessaie.',
  OffErrorCode.rateLimited =>
    'Trop de recherches d’un coup. Attends une minute.',
  _ => 'Open Food Facts ne répond pas. Réessaie plus tard.',
};
