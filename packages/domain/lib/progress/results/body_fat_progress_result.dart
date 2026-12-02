/// Tendance entre fenêtres de mesures, indépendante des objectifs.
enum BodyFatTrendStatus {
  insufficientData,
  decreasing,
  stable,
  increasing,
  unknown,
}

/// Provenance de la méthode de mesure analysée.
enum BodyFatMethodSelection {
  /// Aucune méthode : aucune mesure dans le périmètre.
  none,

  /// Méthode demandée explicitement par l'appelant.
  explicit,

  /// Série « méthode inconnue » demandée explicitement.
  unknown,

  /// Une seule méthode présente dans le périmètre, retenue d'office.
  implicit,

  /// Méthode la plus récente parmi plusieurs : affichage seulement, ne doit
  /// jamais servir à évaluer ni verrouiller un objectif.
  exploratory,
}

class BodyFatProgressResult {
  final String userId;
  final DateTime asOfDay;
  final DateTime? earliestMeasurementDate;
  final String? measurementMethod;
  final int trendWindowDays;
  final BodyFatMethodSelection methodSelection;

  /// Indique si une méthode a été sélectionnée, même si elle est inconnue.
  bool get hasSelectedMethod => methodSelection != BodyFatMethodSelection.none;
  bool get usesUnknownMethod => hasSelectedMethod && measurementMethod == null;

  /// Vrai si l'analyse peut servir à évaluer un objectif.
  bool get isUsableForGoal =>
      hasSelectedMethod &&
      methodSelection != BodyFatMethodSelection.exploratory;

  final double? currentTrendPercentage;
  final double? previousTrendPercentage;
  final double? changeBetweenWindowsPercentagePoints;
  final double? weeklyChangePercentagePoints;
  final int measurementDaysInCurrentWindow;
  final int measurementDaysInPreviousWindow;
  final DateTime? lastMeasurementDate;
  final bool isTrendFresh;
  final BodyFatTrendStatus trendStatus;
  final double goalTolerancePercentagePoints;
  final double comparisonEpsilonPercentagePoints;

  const BodyFatProgressResult({
    required this.userId,
    required this.asOfDay,
    required this.earliestMeasurementDate,
    required this.measurementMethod,
    this.trendWindowDays = 28,
    required this.methodSelection,
    required this.currentTrendPercentage,
    required this.previousTrendPercentage,
    required this.changeBetweenWindowsPercentagePoints,
    required this.weeklyChangePercentagePoints,
    required this.measurementDaysInCurrentWindow,
    required this.measurementDaysInPreviousWindow,
    required this.lastMeasurementDate,
    required this.isTrendFresh,
    required this.trendStatus,
    this.goalTolerancePercentagePoints = 1.0,
    this.comparisonEpsilonPercentagePoints = 1e-9,
  });

  bool get hasUsableCurrentTrend =>
      currentTrendPercentage != null && isTrendFresh;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BodyFatProgressResult &&
          other.userId == userId &&
          other.asOfDay == asOfDay &&
          other.earliestMeasurementDate == earliestMeasurementDate &&
          other.measurementMethod == measurementMethod &&
          other.trendWindowDays == trendWindowDays &&
          other.methodSelection == methodSelection &&
          other.currentTrendPercentage == currentTrendPercentage &&
          other.previousTrendPercentage == previousTrendPercentage &&
          other.changeBetweenWindowsPercentagePoints ==
              changeBetweenWindowsPercentagePoints &&
          other.weeklyChangePercentagePoints == weeklyChangePercentagePoints &&
          other.measurementDaysInCurrentWindow ==
              measurementDaysInCurrentWindow &&
          other.measurementDaysInPreviousWindow ==
              measurementDaysInPreviousWindow &&
          other.lastMeasurementDate == lastMeasurementDate &&
          other.isTrendFresh == isTrendFresh &&
          other.trendStatus == trendStatus &&
          other.goalTolerancePercentagePoints ==
              goalTolerancePercentagePoints &&
          other.comparisonEpsilonPercentagePoints ==
              comparisonEpsilonPercentagePoints;

  @override
  int get hashCode => Object.hashAll([
    userId,
    asOfDay,
    earliestMeasurementDate,
    measurementMethod,
    trendWindowDays,
    methodSelection,
    currentTrendPercentage,
    previousTrendPercentage,
    changeBetweenWindowsPercentagePoints,
    weeklyChangePercentagePoints,
    measurementDaysInCurrentWindow,
    measurementDaysInPreviousWindow,
    lastMeasurementDate,
    isTrendFresh,
    trendStatus,
    goalTolerancePercentagePoints,
    comparisonEpsilonPercentagePoints,
  ]);

  @override
  String toString() =>
      'BodyFatProgressResult('
      'userId: $userId, asOfDay: $asOfDay, '
      'earliestMeasurementDate: $earliestMeasurementDate, '
      'measurementMethod: $measurementMethod, '
      'trendWindowDays: $trendWindowDays, '
      'methodSelection: $methodSelection, '
      'currentTrendPercentage: $currentTrendPercentage, '
      'previousTrendPercentage: $previousTrendPercentage, '
      'changeBetweenWindowsPercentagePoints: $changeBetweenWindowsPercentagePoints, '
      'weeklyChangePercentagePoints: $weeklyChangePercentagePoints, '
      'measurementDaysInCurrentWindow: $measurementDaysInCurrentWindow, '
      'measurementDaysInPreviousWindow: $measurementDaysInPreviousWindow, '
      'lastMeasurementDate: $lastMeasurementDate, '
      'isTrendFresh: $isTrendFresh, trendStatus: $trendStatus, '
      'goalTolerancePercentagePoints: $goalTolerancePercentagePoints, '
      'comparisonEpsilonPercentagePoints: $comparisonEpsilonPercentagePoints)';
}
