/// Texte accepté par l'utilisateur, avec la version actuelle du texte. À
/// augmenter à chaque changement de fond : l'accord est alors redemandé.
enum ConsentKind {
  /// « Les calculs sont des estimations, pas un avis médical. »
  medicalDisclaimer(1),

  /// Politique de confidentialité (page Web). Sans accord sur la version
  /// actuelle, aucune donnée n'est envoyée à Supabase.
  privacyPolicy(1);

  const ConsentKind(this.currentVersion);

  final int currentVersion;
}

/// Accord daté et versionné (décisions du 20 décembre 2026) : si le texte
/// change de version, l'accord est redemandé. Synchronisé et exporté (RGPD).
class Consent {
  Consent({
    required this.userId,
    required this.kind,
    required this.textVersion,
    required this.acceptedAt,
  }) {
    if (userId.trim().isEmpty) throw ArgumentError('Accord sans utilisateur.');
    if (textVersion < 1) {
      throw ArgumentError.value(textVersion, 'textVersion', 'au moins 1');
    }
  }

  final String userId;
  final ConsentKind kind;

  /// Version du texte accepté.
  final int textVersion;
  final DateTime acceptedAt;

  /// Vrai si l'accord couvre la version [current] du texte.
  bool covers(int current) => textVersion >= current;

  /// Vrai si l'accord couvre la version actuelle du texte.
  bool get isCurrent => covers(kind.currentVersion);
}
