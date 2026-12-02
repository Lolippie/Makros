/// - [near] : dans la tolérance d'affichage, mais la cible n'est pas encore
///   atteinte dans le sens de la phase. Ne pose jamais de marqueur.
/// - [reached] : cible atteinte ou dépassée dans le sens de la phase
///   (cut : poids ≤ cible ; bulk : poids ≥ cible). En maintenance, la
///   tolérance définit la zone de stabilité (aucun marqueur historique).
enum WeightGoalState { unknown, stale, notReached, near, reached }

class GoalProgressResult {
  final String goalId;
  final WeightGoalState weightGoalState;

  /// Vrai seulement pour un franchissement frais dans le sens cut/bulk.
  final bool hasExceededWeightTarget;

  const GoalProgressResult({
    required this.goalId,
    required this.weightGoalState,
    required this.hasExceededWeightTarget,
  });

  bool get isEvaluable =>
      weightGoalState == WeightGoalState.notReached ||
      weightGoalState == WeightGoalState.near ||
      weightGoalState == WeightGoalState.reached;
  bool get isNearWeightGoal => weightGoalState == WeightGoalState.near;
  bool get isWeightGoalReached => weightGoalState == WeightGoalState.reached;
  bool get isStale => weightGoalState == WeightGoalState.stale;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GoalProgressResult &&
          other.goalId == goalId &&
          other.weightGoalState == weightGoalState &&
          other.hasExceededWeightTarget == hasExceededWeightTarget;

  @override
  int get hashCode =>
      Object.hash(goalId, weightGoalState, hasExceededWeightTarget);

  @override
  String toString() =>
      'GoalProgressResult(goalId: $goalId, '
      'weightGoalState: $weightGoalState, '
      'hasExceededWeightTarget: $hasExceededWeightTarget)';
}
