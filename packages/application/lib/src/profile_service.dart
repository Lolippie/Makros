import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

class ProfileUpdate {
  const ProfileUpdate({required this.profile, required this.changes});

  final UserProfile profile;

  /// Champs du calcul modifiés : non vide ⇒ proposer de recalculer les
  /// cibles (USR-02). Vide à la création du profil.
  final Set<ProfileField> changes;

  bool get shouldSuggestRecalculation => changes.isNotEmpty;
}

/// Modification du profil avec proposition de recalcul (USR-02). Le
/// recalcul lui-même reste une action confirmée par l'utilisateur ; les
/// cibles d'aujourd'hui et des jours passés restent figées.
class ProfileService {
  ProfileService({required this.profiles});

  final ProfileRepository profiles;

  Future<ProfileUpdate> updateProfile(UserProfile profile) async {
    final before = await profiles.profile(profile.userId);
    await profiles.saveProfile(profile);
    return ProfileUpdate(
      profile: profile,
      changes: before == null
          ? const {}
          : profileChangesAffectingTargets(before, profile),
    );
  }
}
