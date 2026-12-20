/// Interrupteurs fournis au build (`--dart-define`), éteints par défaut.
///
/// Un interrupteur ne fait que masquer une option dans l'app : le serveur
/// reste la vraie barrière (fournisseur désactivé dans Supabase).

/// Connexion par e-mail (inscription, mot de passe oublié). Éteinte tant
/// qu'aucun SMTP personnalisé n'est branché dans Supabase : sans lui, les
/// e-mails n'arrivent qu'aux membres du projet. Allumée par
/// `--dart-define=EMAIL_SIGN_IN=true` (variable GitHub `EMAIL_SIGN_IN`).
/// La connexion Google reste disponible dans tous les cas.
const emailSignInEnabled = bool.fromEnvironment('EMAIL_SIGN_IN');
