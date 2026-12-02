class NutritionActivityRedistributionConfig {
  const NutritionActivityRedistributionConfig({
    this.maxDailyVariationFraction = 0.10,
    this.maxDailyVariationCalories = 200,
    this.caloriesPerScorePoint = 100,
    this.maxActivityScore = 2,
  });

  final double maxDailyVariationFraction;
  final double maxDailyVariationCalories;
  final double caloriesPerScorePoint;
  final double maxActivityScore;

  void validate() {
    if (!maxDailyVariationFraction.isFinite ||
        maxDailyVariationFraction < 0 ||
        maxDailyVariationFraction > 1 ||
        !maxDailyVariationCalories.isFinite ||
        maxDailyVariationCalories < 0 ||
        !caloriesPerScorePoint.isFinite ||
        caloriesPerScorePoint < 0 ||
        !maxActivityScore.isFinite ||
        maxActivityScore <= 0) {
      throw ArgumentError(
        'Configuration de redistribution invalide : valeurs finies, plafonds positifs ou nuls, fraction dans [0,1] et score maximal strictement positif requis.',
      );
    }
  }
}
