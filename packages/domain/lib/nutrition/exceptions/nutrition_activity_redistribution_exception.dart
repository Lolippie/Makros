enum NutritionActivityRedistributionErrorCode {
  invalidDayCount,
  invalidWeekStart,
  duplicateDay,
  missingReference,
  invalidActivityDuration,
}

class NutritionActivityRedistributionException implements Exception {
  const NutritionActivityRedistributionException(this.code, this.message);
  final NutritionActivityRedistributionErrorCode code;
  final String message;
  @override
  String toString() =>
      'NutritionActivityRedistributionException($code): $message';
}
