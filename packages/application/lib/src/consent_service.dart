import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';

/// Version actuelle du texte de l'avertissement médical
/// ([ConsentKind.currentVersion]).
final medicalDisclaimerVersion = ConsentKind.medicalDisclaimer.currentVersion;

/// Version actuelle de la politique de confidentialité.
final privacyPolicyVersion = ConsentKind.privacyPolicy.currentVersion;

/// Adresse de la page de la politique, fournie au build
/// (`--dart-define=PRIVACY_POLICY_URL=…`) ; null si absente.
String? get privacyPolicyUrl {
  const url = String.fromEnvironment('PRIVACY_POLICY_URL');
  return url.isEmpty ? null : url;
}

/// Avertissement médical, à montrer en entier avant tout objectif.
const medicalDisclaimerTitle = 'Une estimation, pas un avis médical';
const medicalDisclaimerIntro =
    'Makros calcule tes besoins avec des formules reconnues et ce que tu '
    'saisis. Il ne remplace pas un professionnel de santé.';
const medicalDisclaimerAdvice =
    'Parles-en d’abord à un médecin ou à un diététicien';
const medicalDisclaimerCases = [
  'Si tu as une maladie ou un traitement',
  'Si tu es enceinte ou si tu allaites',
  'Si tu as, ou as eu, un trouble du comportement alimentaire',
  'Avant un grand changement d’alimentation',
];

/// Version de l'information sur l'envoi des données à l'IA.
const aiDataNoticeVersion = 1;

/// Information à montrer avant le premier appel à [provider].
String aiDataNoticeText(AiProvider provider) {
  final name = switch (provider) {
    AiProvider.gemini => 'Gemini (Google)',
    AiProvider.openRouter => 'OpenRouter',
  };
  final terms = switch (provider) {
    AiProvider.gemini =>
      'Avec l\'offre gratuite de Gemini, Google peut utiliser ce contenu '
          'pour améliorer ses produits.',
    AiProvider.openRouter =>
      'OpenRouter transmet la demande au modèle choisi : les conditions '
          'd\'OpenRouter et de ce modèle s\'appliquent.',
  };
  return 'Pour proposer des repas, Makros envoie à $name : les cibles des '
      'repas demandés (calories et macros), vos préférences (régime, '
      'allergies, exclusions), le contenu de votre garde-manger, les plats '
      'déjà proposés et votre demande libre. Jamais votre nom, votre e-mail, '
      'votre poids ni votre âge. L\'envoi part directement de votre '
      'téléphone, avec votre propre clé, qui reste sur ce téléphone. $terms';
}

/// Accord sur l'envoi des données à un fournisseur d'IA, gardé sur le
/// téléphone comme la clé (jamais synchronisé). Le front l'implémente avec
/// le coffre sécurisé.
abstract interface class AiConsentStore {
  /// Version acceptée et date, ou null.
  Future<({int version, DateTime acceptedAt})?> consent(AiProvider provider);

  Future<void> save(AiProvider provider, int version, DateTime acceptedAt);
}

/// Stockage en mémoire (tests, ou tant que le front n'a pas branché le
/// coffre sécurisé).
class InMemoryAiConsentStore implements AiConsentStore {
  final _consents = <AiProvider, ({int version, DateTime acceptedAt})>{};

  @override
  Future<({int version, DateTime acceptedAt})?> consent(
    AiProvider provider,
  ) async => _consents[provider];

  @override
  Future<void> save(
    AiProvider provider,
    int version,
    DateTime acceptedAt,
  ) async => _consents[provider] = (version: version, acceptedAt: acceptedAt);
}

/// Appel à l'IA refusé : l'information sur l'envoi des données n'a pas été
/// acceptée pour ce fournisseur (ou une version plus ancienne).
class AiConsentRequiredException implements Exception {
  const AiConsentRequiredException(this.provider);

  final AiProvider provider;

  @override
  String toString() =>
      'AiConsentRequiredException: accord requis pour ${provider.name}.';
}

/// Avertissement médical et information avant l'IA (décisions du
/// 20 décembre 2026) : textes, accords datés et versionnés.
class ConsentService {
  ConsentService({
    required this.consents,
    required this.aiConsents,
    this.clock = systemClock,
  });

  final ConsentRepository consents;
  final AiConsentStore aiConsents;
  final Clock clock;

  /// Vrai si l'avertissement médical (version actuelle) reste à accepter.
  /// Sans accord, aucune cible n'est calculée.
  Future<bool> needsMedicalDisclaimer(String userId) async {
    final c = await consents.consent(userId, ConsentKind.medicalDisclaimer);
    return c == null || !c.covers(medicalDisclaimerVersion);
  }

  Future<void> acceptMedicalDisclaimer(String userId) => consents.record(
    Consent(
      userId: userId,
      kind: ConsentKind.medicalDisclaimer,
      textVersion: medicalDisclaimerVersion,
      acceptedAt: clock(),
    ),
  );

  /// Vrai si la politique de confidentialité (version actuelle) reste à
  /// accepter. À montrer avant l'inscription ; sans accord, la
  /// synchronisation n'envoie rien ([PrivacyPolicyNotAcceptedException]).
  Future<bool> needsPrivacyPolicy(String userId) async {
    final c = await consents.consent(userId, ConsentKind.privacyPolicy);
    return c == null || !c.isCurrent;
  }

  /// Accord sur la politique, avec l'identifiant local avant l'inscription
  /// (rattaché ensuite au compte par `SyncEngine.adoptLocalData`).
  Future<void> acceptPrivacyPolicy(String userId) => consents.record(
    Consent(
      userId: userId,
      kind: ConsentKind.privacyPolicy,
      textVersion: privacyPolicyVersion,
      acceptedAt: clock(),
    ),
  );

  /// Vrai si l'information sur l'envoi des données à [provider] reste à
  /// accepter.
  Future<bool> needsAiNotice(AiProvider provider) async {
    final c = await aiConsents.consent(provider);
    return c == null || c.version < aiDataNoticeVersion;
  }

  Future<void> acceptAiNotice(AiProvider provider) =>
      aiConsents.save(provider, aiDataNoticeVersion, clock());
}
