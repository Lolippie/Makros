import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';

/// Accord sur la politique de confidentialité, exigé avant tout envoi par
/// la synchronisation. Horloge fixe : un accord daté « maintenant » serait
/// plus récent que les horloges simulées et renvoyé à chaque synchro.
Future<void> acceptPrivacyPolicy(MakrosDatabase db, String userId) =>
    ConsentRepository(db, clock: () => DateTime.utc(2026, 12, 1)).record(
      Consent(
        userId: userId,
        kind: ConsentKind.privacyPolicy,
        textVersion: ConsentKind.privacyPolicy.currentVersion,
        acceptedAt: DateTime.utc(2026, 12, 1),
      ),
    );
