import 'package:makros_data/makros_data.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

/// Estimation d'évolution vers le poids cible (NUT-07).
class ProgressService {
  ProgressService({
    required this.profiles,
    required this.measurements,
    this.weightProgress = const WeightProgressService(),
  });

  final ProfileRepository profiles;
  final MeasurementRepository measurements;
  final WeightProgressService weightProgress;

  /// Projection à partir des pesées et du poids cible de l'objectif actif
  /// au jour [today] (jour local). Sans pesée :
  /// [WeightProjectionStatus.insufficientData].
  Future<WeightProjection> weightProjection(
    String userId, {
    required DateTime today,
  }) async {
    final goal = (await profiles.activeGoal(userId, today))?.value;
    final target = goal?.targetWeight;
    if (target == null) {
      return const WeightProjection(status: WeightProjectionStatus.noTarget);
    }
    final weights = await measurements.weights(userId);
    if (weights.isEmpty) {
      return const WeightProjection(
        status: WeightProjectionStatus.insufficientData,
      );
    }
    // Le poids de référence ne sert qu'à la suggestion de recalcul, pas à
    // la projection : la dernière pesée suffit.
    return projectWeight(
      weightProgress.analyze(
        userId: userId,
        measurements: weights,
        referenceWeightKg: weights.last.weight,
        asOf: today,
        targetWeightKg: target,
      ),
    );
  }
}
