import 'package:flutter/material.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/account/account.dart';
import 'src/account/auth_gateway.dart';
import 'src/account/supabase_auth_gateway.dart';
import 'src/app/makros_app.dart';
import 'src/data/app_storage.dart';
import 'src/data/open_storage.dart'
    if (dart.library.js_interop) 'src/data/open_storage_web.dart';
import 'src/data/providers.dart';

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  // L'écran d'ouverture reste affiché le temps d'ouvrir la base.
  FlutterNativeSplash.preserve(widgetsBinding: binding);
  AppStorage? storage;
  AuthGateway? auth;
  try {
    storage = await openAppStorage();
    if (storage != null) auth = await openAuthGateway();
  } catch (error, stack) {
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stack, library: 'makros'),
    );
  }
  runApp(
    storage == null
        ? const UnavailableApp()
        : ProviderScope(
            overrides: [
              storageProvider.overrideWithValue(storage),
              authGatewayProvider.overrideWithValue(auth),
            ],
            child: const MakrosApp(),
          ),
  );
  FlutterNativeSplash.remove();
}
