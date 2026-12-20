/// Texte accepté par l'utilisateur.
enum ConsentKind {
  /// « Les calculs sont des estimations, pas un avis médical. »
  medicalDisclaimer,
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
}
