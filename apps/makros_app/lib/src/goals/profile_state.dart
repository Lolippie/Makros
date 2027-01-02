import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import '../account/account.dart';
import '../data/providers.dart';

/// Tout ce que montrent le profil et le parcours d'objectif.
class ProfileState {
  const ProfileState({
    required this.userId,
    required this.today,
    required this.profile,
    required this.goal,
    required this.weight,
    required this.previewer,
    required this.upcoming,
    required this.needsDisclaimer,
  });

  final String userId;
  final DateTime today;
  final UserProfile? profile;
  final UserGoal? goal;

  /// Dernière pesée.
  final WeightHistory? weight;
  final TargetPreviewer previewer;

  /// Cibles déjà calculées, à partir de demain.
  final List<DailyTargetSnapshot> upcoming;
  final bool needsDisclaimer;

  List<UsualSport> get sport => previewer.sport;

  /// Calories par jour en moyenne dès demain, ou null.
  double? get averageKcal => upcoming.firstOrNull?.referenceCaloriesKcal;
}

final profileStateProvider = FutureProvider<ProfileState>((ref) async {
  ref.watch(revisionProvider);
  final userId = ref.watch(userIdProvider);
  final today = ref.watch(todayProvider);
  final service = ref.watch(targetServiceProvider);
  final goals = ref.watch(goalServiceProvider);
  final consents = ref.watch(consentServiceProvider);
  final weights = await service.measurements.weights(userId);
  return ProfileState(
    userId: userId,
    today: today,
    profile: await service.profiles.profile(userId),
    goal: await goals.current(userId, today),
    weight: weights.lastOrNull,
    previewer: await service.previewer(userId, today: today),
    upcoming: await service.targets.targetsBetween(
      userId,
      today.add(const Duration(days: 1)),
      today.add(const Duration(days: 14)),
    ),
    needsDisclaimer: await consents.needsMedicalDisclaimer(userId),
  );
});

/// Calcule les cibles des semaines qui arrivent : à l'ouverture, au
/// changement de jour et après une synchronisation.
final targetUpkeepProvider = FutureProvider<void>((ref) {
  ref.watch(syncProvider);
  return ref
      .watch(targetServiceProvider)
      .extend(ref.watch(userIdProvider), today: ref.watch(todayProvider));
});
