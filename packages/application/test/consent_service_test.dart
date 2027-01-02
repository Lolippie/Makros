import 'package:drift/native.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 20, 9);
  late MakrosDatabase db;
  late ConsentRepository consents;
  late ConsentService service;

  setUp(() {
    db = MakrosDatabase(NativeDatabase.memory());
    consents = ConsentRepository(db, clock: () => now);
    service = ConsentService(
      consents: consents,
      aiConsents: InMemoryAiConsentStore(),
      clock: () => now,
    );
  });
  tearDown(() => db.close());

  test('avertissement médical : demandé, accepté, daté et versionné', () async {
    expect(await service.needsMedicalDisclaimer('u1'), isTrue);
    await service.acceptMedicalDisclaimer('u1');
    expect(await service.needsMedicalDisclaimer('u1'), isFalse);
    final c = (await consents.consent('u1', ConsentKind.medicalDisclaimer))!;
    expect(c.textVersion, medicalDisclaimerVersion);
    expect(c.acceptedAt, now);
    expect(await service.needsMedicalDisclaimer('u2'), isTrue);
  });

  test('ancienne version du texte : accord redemandé', () async {
    final old = Consent(
      userId: 'u1',
      kind: ConsentKind.medicalDisclaimer,
      textVersion: 1,
      acceptedAt: now,
    );
    expect(old.covers(1), isTrue);
    expect(old.covers(2), isFalse);
  });

  test('IA : information acceptée par fournisseur', () async {
    expect(await service.needsAiNotice(AiProvider.gemini), isTrue);
    await service.acceptAiNotice(AiProvider.gemini);
    expect(await service.needsAiNotice(AiProvider.gemini), isFalse);
    expect(await service.needsAiNotice(AiProvider.openRouter), isTrue);
  });

  test('textes : rien de personnel envoyé, conditions du fournisseur', () {
    final gemini = aiDataNoticeText(AiProvider.gemini);
    expect(gemini, contains('Jamais votre nom'));
    expect(gemini, contains('améliorer ses produits'));
    expect(aiDataNoticeText(AiProvider.openRouter), contains('OpenRouter'));
    expect(medicalDisclaimerTitle, contains('pas un avis médical'));
    expect(medicalDisclaimerIntro, contains('professionnel de santé'));
  });

  test('politique de confidentialité : demandée puis acceptée', () async {
    expect(await service.needsPrivacyPolicy('local'), isTrue);
    await service.acceptPrivacyPolicy('local');
    expect(await service.needsPrivacyPolicy('local'), isFalse);
    final c = (await consents.consent('local', ConsentKind.privacyPolicy))!;
    expect(c.textVersion, privacyPolicyVersion);
    expect(c.isCurrent, isTrue);
    // Sans --dart-define=PRIVACY_POLICY_URL : pas d'adresse.
    expect(privacyPolicyUrl, isNull);
  });
}
