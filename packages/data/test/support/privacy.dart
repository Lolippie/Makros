import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';

/// Accord sur la politique de confidentialité, exigé avant tout envoi par
/// la synchronisation.
Future<void> acceptPrivacyPolicy(MakrosDatabase db, String userId) =>
    ConsentRepository(db).record(
      Consent(
        userId: userId,
        kind: ConsentKind.privacyPolicy,
        textVersion: ConsentKind.privacyPolicy.currentVersion,
        acceptedAt: DateTime.utc(2026, 12, 1),
      ),
    );
