import 'package:makros_data/makros_data.dart';

/// Refus ou panne, avec la phrase à montrer.
enum AuthFailure implements Exception {
  credentials(
    'Adresse ou mot de passe incorrect. Réessaie ou choisis un nouveau mot '
    'de passe.',
  ),
  emailNotConfirmed('Confirme d’abord ton adresse e-mail.'),
  code(
    'Ce code est incorrect ou a expiré. Vérifie-le ou demandes-en un autre.',
  ),
  weakPassword(
    'Mot de passe trop simple. Allonge-le et mélange lettres et chiffres.',
  ),
  samePassword('Choisis un mot de passe différent de l’ancien.'),
  tooMany('Trop d’essais. Réessaie dans quelques minutes.'),
  network('Pas de connexion. Vérifie ton réseau, puis réessaie.'),
  unavailable('Cette connexion n’est pas disponible pour le moment.'),
  google('La connexion avec Google n’a pas abouti. Réessaie.'),
  otherAccount(
    'Ce téléphone contient les données d’un autre compte. Reconnecte-toi '
    'avec celui-ci, puis déconnecte-toi pour en changer.',
  ),
  unknown('Un problème est survenu. Réessaie.');

  const AuthFailure(this.message);

  final String message;
}

/// Connexion au compte. Toute erreur sort en [AuthFailure].
abstract interface class AuthGateway {
  /// Compte de la session en cours ; null si déconnecté.
  String? get userId;
  String? get email;

  /// Émis quand la session se ferme, y compris sans action de l'utilisateur.
  Stream<void> get signedOut;

  bool get googleAvailable;

  /// Faux si l'utilisateur ferme le sélecteur de compte.
  Future<bool> signInWithGoogle();

  Future<void> signIn(String email, String password);

  /// Vrai si l'adresse doit être confirmée par un code.
  Future<bool> signUp(String email, String password);
  Future<void> confirmSignUp(String email, String code);
  Future<void> resendSignUpCode(String email);

  Future<void> sendRecoveryCode(String email);
  Future<void> confirmRecovery(String email, String code);
  Future<void> updatePassword(String password);

  /// Ferme la session sur ce téléphone, même hors ligne.
  Future<void> signOut();

  RemoteStore remoteStore(MakrosDatabase database);
}
