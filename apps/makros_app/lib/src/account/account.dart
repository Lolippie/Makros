import 'dart:async';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';

import '../data/app_storage.dart';
import '../data/providers.dart';
import 'auth_gateway.dart';

/// Fourni au démarrage ; null si l'app est construite sans Supabase.
final authGatewayProvider = Provider<AuthGateway?>((ref) => null);

final emailSignInProvider = Provider((ref) => emailSignInEnabled);

/// Faux s'il n'y a aucun moyen de se connecter : l'app n'en parle alors pas.
final canSignInProvider = Provider((ref) {
  final gateway = ref.watch(authGatewayProvider);
  return gateway != null &&
      (gateway.googleAvailable || ref.watch(emailSignInProvider));
});

final consentServiceProvider = Provider(
  (ref) => ConsentService(
    consents: ConsentRepository(ref.watch(databaseProvider)),
    // Accords pour l'IA : à ranger dans le coffre avec ses écrans.
    aiConsents: InMemoryAiConsentStore(),
  ),
);

class Account {
  const Account(this.email);

  final String? email;
}

/// Compte connecté ; null sinon.
class AccountNotifier extends Notifier<Account?> {
  AuthGateway get _gateway => ref.read(authGatewayProvider)!;

  @override
  Account? build() {
    final closed = ref
        .watch(authGatewayProvider)
        ?.signedOut
        .listen((_) => state = null);
    ref.onDispose(() => closed?.cancel());
    return null;
  }

  /// Au lancement : reprend la session gardée par le téléphone.
  Future<void> resume() async {
    if (ref.read(authGatewayProvider)?.userId == null) return;
    try {
      await attach();
    } on AuthFailure {
      // Session d'un autre compte : fermée, l'app continue en local.
    }
  }

  /// Relie les données du téléphone au compte qui vient de se connecter, puis
  /// synchronise en arrière-plan. Sans effet si c'est déjà fait.
  Future<void> attach() async {
    final id = _gateway.userId;
    if (id == null) throw AuthFailure.unknown;
    final owner = ref.read(ownerProvider);
    if (owner.id != id) {
      // Ne jamais envoyer les données d'un compte vers un autre.
      if (owner.status == OwnerStatus.account) {
        await _gateway.signOut();
        throw AuthFailure.otherAccount;
      }
      final database = ref.read(databaseProvider);
      await SyncEngine(
        database,
        _gateway.remoteStore(database),
        userId: id,
      ).adoptLocalData(owner.id);
    }
    if (owner.id != id || owner.status != OwnerStatus.account) {
      await ref
          .read(ownerProvider.notifier)
          .save(Owner(id, OwnerStatus.account));
    }
    state = Account(_gateway.email);
    unawaited(ref.read(syncProvider.notifier).run());
  }

  /// Envoie les dernières saisies, puis efface ce téléphone. Rend faux, sans
  /// rien effacer, si l'envoi échoue et que [force] est faux.
  Future<bool> signOut({bool force = false}) async {
    final sync = ref.read(syncProvider.notifier);
    if (!force && await sync.run() != SyncStatus.done) return false;
    await sync.stop();
    state = null;
    await _gateway.signOut();
    await PrivacyService(ref.read(databaseProvider)).wipeLocalData();
    await ref
        .read(ownerProvider.notifier)
        .save(Owner(newUuid(), OwnerStatus.undecided));
    return true;
  }
}

final accountProvider = NotifierProvider<AccountNotifier, Account?>(
  AccountNotifier.new,
);

enum SyncStatus {
  done,
  failed,

  /// Rien n'est envoyé sans accord sur la politique de confidentialité.
  policyRequired,
}

/// Synchronise à la connexion, quelques secondes après une saisie, et quand
/// l'app s'ouvre ou se ferme. Un échec est retenté à l'occasion suivante.
class SyncNotifier extends Notifier<SyncStatus> {
  static const delay = Duration(seconds: 5);

  Timer? _timer;
  Future<SyncStatus>? _running;

  @override
  SyncStatus build() {
    final database = ref.watch(databaseProvider);
    final updates = database
        .tableUpdates(TableUpdateQuery.onAllTables(database.syncedTables))
        .listen((_) {
          // La synchronisation écrit aussi : ne pas se relancer soi-même.
          if (_running == null && _connected) {
            _timer?.cancel();
            _timer = Timer(delay, _auto);
          }
        });
    final lifecycle = AppLifecycleListener(onResume: _auto, onHide: _auto);
    ref.onDispose(() {
      _timer?.cancel();
      updates.cancel();
      lifecycle.dispose();
    });
    return SyncStatus.done;
  }

  bool get _connected => ref.read(accountProvider) != null;

  void _auto() {
    if (_running == null && _connected) unawaited(run());
  }

  /// Passe complète, commencée après cet appel.
  Future<SyncStatus> run() async {
    await _idle();
    _timer?.cancel();
    final pass = _running = _pass();
    final result = await pass;
    // Laisse passer les notifications des dernières écritures.
    await Future<void>(() {});
    _running = null;
    if (ref.mounted) state = result;
    return result;
  }

  Future<void> _idle() async {
    while (_running != null) {
      await _running;
      await Future<void>(() {});
    }
  }

  /// Attend la passe en cours et oublie son résultat.
  Future<void> stop() async {
    await _idle();
    _timer?.cancel();
    state = SyncStatus.done;
  }

  Future<SyncStatus> _pass() async {
    final gateway = ref.read(authGatewayProvider);
    final owner = ref.read(ownerProvider);
    if (gateway == null || gateway.userId != owner.id) {
      return SyncStatus.failed;
    }
    final database = ref.read(databaseProvider);
    try {
      await SyncEngine(
        database,
        gateway.remoteStore(database),
        userId: owner.id,
      ).sync();
      return SyncStatus.done;
    } on PrivacyPolicyNotAcceptedException {
      return SyncStatus.policyRequired;
    } catch (error) {
      debugPrint('Synchronisation reportée (${error.runtimeType}).');
      return SyncStatus.failed;
    }
  }
}

final syncProvider = NotifierProvider<SyncNotifier, SyncStatus>(
  SyncNotifier.new,
);
