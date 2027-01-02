import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makros_app/src/account/auth_gateway.dart';
import 'package:makros_app/src/account/supabase_auth_gateway.dart';
import 'package:makros_app/src/data/app_storage.dart';
import 'package:makros_data/makros_data.dart';
import 'package:supabase/supabase.dart' show AuthException;

import 'support.dart';

const account = 'compte-1';
const mail = 'lea@exemple.fr';

/// Serveur en mémoire qu'on peut couper, et qui compte les lectures.
class FakeRemote implements RemoteStore {
  FakeRemote(this.inner);

  final InMemoryRemoteStore inner;
  bool offline = false;
  int passes = 0;

  @override
  Future<List<Map<String, Object?>>> changesSince(
    String table,
    DateTime? cursor,
  ) {
    if (offline) throw StateError('hors ligne');
    if (table == 'meals') passes++;
    return inner.changesSince(table, cursor);
  }

  @override
  Future<void> upsert(String table, List<Map<String, Object?>> rows) =>
      inner.upsert(table, rows);
}

class FakeAuth implements AuthGateway {
  FakeAuth(MakrosDatabase db)
    : remote = FakeRemote(InMemoryRemoteStore.forDatabase(db));

  final FakeRemote remote;
  final calls = <String>[];
  final _closed = StreamController<void>.broadcast();
  AuthFailure? failure;
  bool googleCancelled = false;

  @override
  String? userId;
  @override
  String? get email => userId == null ? null : mail;
  @override
  Stream<void> get signedOut => _closed.stream;
  @override
  bool googleAvailable = true;

  void open([String id = account]) => remote.inner.currentUserId = userId = id;

  Future<void> _call(String name) async {
    calls.add(name);
    if (failure case final f?) {
      failure = null;
      throw f;
    }
  }

  @override
  Future<bool> signInWithGoogle() async {
    await _call('google');
    if (googleCancelled) return false;
    open();
    return true;
  }

  @override
  Future<void> signIn(String email, String password) async {
    await _call('signIn $email');
    open();
  }

  @override
  Future<bool> signUp(String email, String password) async {
    await _call('signUp $email');
    return true;
  }

  @override
  Future<void> confirmSignUp(String email, String code) async {
    await _call('confirm $code');
    open();
  }

  @override
  Future<void> resendSignUpCode(String email) => _call('resend');
  @override
  Future<void> sendRecoveryCode(String email) => _call('recover $email');

  @override
  Future<void> confirmRecovery(String email, String code) async {
    await _call('recovery $code');
    open();
  }

  @override
  Future<void> updatePassword(String password) => _call('password');

  @override
  Future<void> signOut() async {
    calls.add('signOut');
    remote.inner.currentUserId = userId = null;
    _closed.add(null);
  }

  @override
  RemoteStore remoteStore(MakrosDatabase database) => remote;
}

void main() {
  late FakeAuth auth;
  late List<Owner> owners;
  setUp(() => owners = []);

  Future<MakrosDatabase> start(
    WidgetTester tester, {
    OwnerStatus status = OwnerStatus.undecided,
    bool emailSignIn = true,
    bool filled = true,
    void Function(FakeAuth auth)? setup,
    double textScale = 1,
    Size size = const Size(390, 844),
  }) => startApp(
    tester,
    status: status,
    emailSignIn: emailSignIn,
    filled: filled,
    textScale: textScale,
    size: size,
    onOwner: owners.add,
    auth: (db) {
      auth = FakeAuth(db);
      setup?.call(auth);
      return auth;
    },
  );

  Finder field(String label) => find.descendant(
    of: find.bySemanticsLabel(label),
    matching: find.byType(EditableText),
  );
  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Ouvrir le menu'));
    await tester.pumpAndSettle();
  }

  testWidgets('sans compte : accueil direct, choix retenu', (tester) async {
    await start(tester);
    await tap(tester, 'Continuer sans compte');
    expect(find.byTooltip('Voir la semaine'), findsOneWidget);
    expect(owners.single.id, user);
    expect(owners.single.status, OwnerStatus.local);
    expect(auth.calls, isEmpty);
  });

  testWidgets('e-mail désactivé : Google seul', (tester) async {
    await start(tester, emailSignIn: false);
    expect(find.text('Continuer avec Google'), findsOneWidget);
    expect(find.text('Continuer avec un e-mail'), findsNothing);
  });

  testWidgets('Google : politique, rattachement et envoi des repas', (
    tester,
  ) async {
    final db = await start(tester);
    await tap(tester, 'Continuer avec Google');
    expect(auth.calls, isEmpty);
    await tap(tester, 'Pas maintenant');
    expect(auth.calls, isEmpty);
    await tap(tester, 'Continuer avec Google');
    await tap(tester, 'J’accepte');
    expect(find.text('Tu es connecté'), findsOneWidget);
    expect(owners.single.id, account);
    expect(await MealRepository(db).mealsOn(account, today), hasLength(2));
    expect(auth.remote.inner.rows('meals'), hasLength(2));
    await tap(tester, 'Voir ma journée');
    expect(find.byTooltip('Voir la semaine'), findsOneWidget);
    expect(find.text('Skyr'), findsWidgets);
  });

  testWidgets('Google annulé : on reste, sans erreur', (tester) async {
    await start(tester, setup: (a) => a.googleCancelled = true);
    await tap(tester, 'Continuer avec Google');
    await tap(tester, 'J’accepte');
    expect(find.text('Continuer avec Google'), findsOneWidget);
    expect(owners, isEmpty);
  });

  testWidgets('inscription : contrôles, code refusé puis accepté', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, 'Continuer avec un e-mail');
    await tap(tester, 'Créer un compte');
    await tester.enterText(field('Adresse e-mail'), 'lea');
    await tester.enterText(field('Mot de passe'), 'court');
    await tap(tester, 'Créer mon compte');
    expect(find.textContaining('nom@exemple.fr'), findsOneWidget);
    expect(find.textContaining('8 au moins'), findsOneWidget);
    await tester.enterText(field('Adresse e-mail'), ' $mail ');
    await tester.enterText(field('Mot de passe'), 'motdepasse1');
    await tap(tester, 'Créer mon compte');
    await tap(tester, 'J’accepte');
    expect(auth.calls, ['signUp $mail']);
    expect(find.textContaining('Renvoyer un code dans'), findsOneWidget);
    auth.failure = AuthFailure.code;
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump();
    await tap(tester, 'Valider');
    expect(find.text(AuthFailure.code.message), findsOneWidget);
    await tap(tester, 'Valider');
    expect(find.text('Tu es connecté'), findsOneWidget);
  });

  testWidgets('connexion refusée, puis adresse à confirmer', (tester) async {
    await start(tester, setup: (a) => a.failure = AuthFailure.credentials);
    await tap(tester, 'Continuer avec un e-mail');
    await tester.enterText(field('Adresse e-mail'), mail);
    await tester.enterText(field('Mot de passe'), 'x');
    await tester.tap(find.widgetWithText(FilledButton, 'Se connecter'));
    await tester.pumpAndSettle();
    expect(find.text(AuthFailure.credentials.message), findsOneWidget);
    auth.failure = AuthFailure.emailNotConfirmed;
    await tester.tap(find.widgetWithText(FilledButton, 'Se connecter'));
    await tester.pumpAndSettle();
    expect(auth.calls.last, 'resend');
    expect(find.text('Entre le code'), findsOneWidget);
  });

  testWidgets('mot de passe oublié ; abandonner ferme la session', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, 'Continuer avec un e-mail');
    await tester.enterText(field('Adresse e-mail'), mail);
    await tap(tester, 'Mot de passe oublié ?');
    Future<void> toNewPassword() async {
      await tap(tester, 'Recevoir un code');
      await tester.enterText(find.byType(TextField), '654321');
      await tester.pump();
      await tap(tester, 'Valider');
      expect(find.text('Enregistrer et me connecter'), findsOneWidget);
    }

    await toNewPassword();
    await tester.tap(find.byTooltip('Retour'));
    await tester.pumpAndSettle();
    expect(auth.calls.last, 'signOut');
    await toNewPassword();
    await tester.enterText(field('Nouveau mot de passe'), 'nouveau-mdp');
    await tap(tester, 'Enregistrer et me connecter');
    expect(find.text('Tu es connecté'), findsOneWidget);
    expect(auth.calls.where((c) => c == 'signOut'), hasLength(1));
  });

  testWidgets('compte sans accord : demandé avant tout envoi', (tester) async {
    await start(tester, status: OwnerStatus.local);
    await openMenu(tester);
    await tap(tester, 'Se connecter');
    await tap(tester, 'Continuer avec un e-mail');
    await tester.enterText(field('Adresse e-mail'), mail);
    await tester.enterText(field('Mot de passe'), 'motdepasse1');
    await tester.tap(find.widgetWithText(FilledButton, 'Se connecter'));
    await tester.pumpAndSettle();
    expect(find.text('Tes données restent à toi'), findsOneWidget);
    expect(auth.remote.inner.rows('meals'), isEmpty);
    await tap(tester, 'J’accepte');
    expect(auth.remote.inner.rows('meals'), hasLength(2));
    await tap(tester, 'Voir ma journée');
    expect(find.byTooltip('Voir la semaine'), findsOneWidget);
  });

  Future<MakrosDatabase> connected(WidgetTester tester) async {
    final db = await start(tester, setup: (a) => a.googleAvailable = true);
    await tap(tester, 'Continuer avec Google');
    await tap(tester, 'J’accepte');
    await tap(tester, 'Voir ma journée');
    return db;
  }

  testWidgets('une saisie part seule, sans boucle', (tester) async {
    final db = await connected(tester);
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    final before = auth.remote.passes;
    await MealRepository(db).deleteMeal('m2');
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(auth.remote.passes, before + 1);
    final row = auth.remote.inner
        .rows('meals')
        .singleWhere((r) => r['id'] == 'm2');
    expect(row['deleted_at'], isNotNull);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(auth.remote.passes, before + 1);
  });

  testWidgets('déconnexion : envoi, puis téléphone vidé', (tester) async {
    final db = await connected(tester);
    await openMenu(tester);
    await tap(tester, 'Se déconnecter');
    expect(find.textContaining(mail), findsOneWidget);
    await tap(tester, 'Déconnexion');
    expect(find.text('Continuer sans compte'), findsOneWidget);
    expect(await MealRepository(db).mealsOn(account, today), isEmpty);
    expect(auth.remote.inner.rows('meals'), hasLength(2));
    expect(owners.last.status, OwnerStatus.undecided);
    expect(owners.last.id, isNot(anyOf(user, account)));
    // Se reconnecter ramène tout.
    await tap(tester, 'Continuer avec Google');
    await tap(tester, 'J’accepte');
    await tap(tester, 'Voir ma journée');
    expect(find.text('Skyr'), findsWidgets);
  });

  testWidgets('déconnexion hors ligne : rien effacé sans confirmation', (
    tester,
  ) async {
    final db = await connected(tester);
    auth.remote.offline = true;
    await openMenu(tester);
    await tap(tester, 'Se déconnecter');
    await tap(tester, 'Déconnexion');
    expect(find.text('Saisies non envoyées'), findsOneWidget);
    expect(await MealRepository(db).mealsOn(account, today), hasLength(2));
    await tap(tester, 'Quitter');
    expect(await MealRepository(db).mealsOn(account, today), isEmpty);
  });

  testWidgets('session expirée : un autre compte est refusé', (tester) async {
    final db = await start(tester, status: OwnerStatus.account);
    await openMenu(tester);
    await tap(tester, 'Se connecter');
    await tap(tester, 'Continuer avec Google');
    await tap(tester, 'J’accepte');
    expect(find.text(AuthFailure.otherAccount.message), findsOneWidget);
    expect(auth.userId, isNull);
    expect(owners, isEmpty);
    expect(auth.remote.inner.rows('meals'), isEmpty);
    expect(await MealRepository(db).mealsOn(user, today), hasLength(2));
  });

  testWidgets('au lancement, la session gardée est reprise', (tester) async {
    await start(
      tester,
      status: OwnerStatus.account,
      setup: (a) => a.open(user),
    );
    // Accord absent : demandé, puis envoyé.
    await tap(tester, 'J’accepte');
    expect(auth.remote.inner.rows('meals'), hasLength(2));
    await openMenu(tester);
    expect(find.text('Se déconnecter'), findsOneWidget);
  });

  testWidgets('petit écran et gros texte : rien ne déborde', (tester) async {
    await start(tester, size: const Size(320, 568), textScale: 2);
    await tap(tester, 'Continuer avec un e-mail');
    await tap(tester, 'Créer un compte');
    await tester.enterText(field('Adresse e-mail'), mail);
    await tester.enterText(field('Mot de passe'), 'motdepasse1');
    await tap(tester, 'Créer mon compte');
    await tap(tester, 'J’accepte');
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump();
    await tap(tester, 'Valider');
    expect(find.text('Tu es connecté'), findsOneWidget);
  });

  test('codes Supabase traduits', () {
    AuthFailure of(String code) =>
        authFailureFor(AuthException('', code: code));
    expect(of('invalid_credentials'), AuthFailure.credentials);
    expect(of('otp_expired'), AuthFailure.code);
    expect(of('email_provider_disabled'), AuthFailure.unavailable);
    expect(of('autre'), AuthFailure.unknown);
    expect(
      authFailureFor(AuthException('', statusCode: '429')),
      AuthFailure.tooMany,
    );
  });
}
