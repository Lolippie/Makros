import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/account.dart';
import '../account/welcome_screen.dart';
import '../data/app_storage.dart';
import '../data/providers.dart';
import '../theme.dart';
import 'shell.dart';

class MakrosApp extends ConsumerStatefulWidget {
  const MakrosApp({super.key});

  @override
  ConsumerState<MakrosApp> createState() => _MakrosAppState();
}

class _MakrosAppState extends ConsumerState<MakrosApp> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(accountProvider.notifier).resume());
  }

  @override
  Widget build(BuildContext context) {
    final undecided =
        ref.watch(ownerProvider).status == OwnerStatus.undecided &&
        ref.watch(canSignInProvider);
    return MaterialApp(
      title: 'Makros',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: undecided ? const WelcomeScreen() : const Shell(),
    );
  }
}

/// Pas de base locale : sur le Web, ou si elle ne s'ouvre pas.
class UnavailableApp extends StatelessWidget {
  const UnavailableApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Makros',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    home: Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Makros', style: display(36)),
              const SizedBox(height: 12),
              const Text(
                kIsWeb
                    ? 'La consultation sur le Web arrive bientôt. Pour '
                          'l’instant, utilise l’application Android.'
                    : 'Impossible d’ouvrir tes données. Ferme puis rouvre '
                          'l’application.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
