import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../widgets/sheet.dart';
import 'account.dart';

/// Confirme la déconnexion ; prévient si des saisies n'ont pas pu partir.
class SignOutSheet extends ConsumerStatefulWidget {
  const SignOutSheet({super.key});

  @override
  ConsumerState<SignOutSheet> createState() => _SignOutSheetState();
}

class _SignOutSheetState extends ConsumerState<SignOutSheet> {
  late final _email = ref.read(accountProvider)?.email;
  bool _busy = false;
  bool _unsent = false;
  bool _failed = false;

  Future<void> _signOut() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    final navigator = Navigator.of(context);
    try {
      final done = await ref
          .read(accountProvider.notifier)
          .signOut(force: _unsent);
      if (done) {
        navigator.popUntil((route) => route.isFirst);
      } else if (mounted) {
        setState(() => _unsent = true);
      }
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack, library: 'makros'),
      );
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: SheetFrame(
      title: _unsent ? 'Saisies non envoyées' : 'Se déconnecter ?',
      content: SingleChildScrollView(
        child: Semantics(
          liveRegion: true,
          child: Text(
            _failed
                ? 'La déconnexion a échoué. Réessaie.'
                : _unsent
                ? 'Tes dernières saisies n’ont pas pu rejoindre ton compte. '
                      'Si tu te déconnectes maintenant, elles seront perdues.'
                : '${_email == null ? '' : 'Compte $_email. '}Tes données '
                      'restent sur ton compte, mais elles sont effacées de '
                      'ce téléphone.',
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _busy ? null : _signOut,
          child: Text(
            _busy
                ? 'Envoi…'
                : _unsent
                ? 'Quitter'
                : 'Déconnexion',
          ),
        ),
      ],
    ),
  );
}
