/// Unité de saisie d'une quantité.
enum QuantityUnit { gram, milliliter, serving }

/// Base des valeurs nutritionnelles d'un aliment (Open Food Facts publie
/// pour 100 g, ou pour 100 ml pour la plupart des boissons).
enum NutritionBasis {
  per100g(QuantityUnit.gram),
  per100ml(QuantityUnit.milliliter);

  const NutritionBasis(this.unit);

  /// Unité de saisie naturelle pour cette base.
  final QuantityUnit unit;
}
