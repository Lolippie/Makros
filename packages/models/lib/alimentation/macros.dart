class Macros {
  final double calories;
  final double protein;
  final double carbohydrates;
  final double fat;

  /// Fibres en grammes. `null` signifie « inconnu » (donnée absente, par
  /// exemple sur une fiche Open Food Facts) : ce n'est jamais assimilé à 0.
  /// Pour une cible, `null` ou 0 signifie que les fibres ne sont pas suivies.
  final double? fiber;

  const Macros({
    required this.calories,
    required this.protein,
    required this.carbohydrates,
    required this.fat,
    this.fiber,
  });

  /// Élément neutre des sommes : un ensemble vide d'aliments contient
  /// zéro fibre connue.
  static const Macros zero = Macros(
    calories: 0,
    protein: 0,
    carbohydrates: 0,
    fat: 0,
    fiber: 0,
  );

  bool get hasKnownFiber => fiber != null;

  /// Vrai si les macros apportent nettement plus d'énergie que les calories
  /// annoncées (4/4/9 kcal par gramme) : erreur de saisie probable.
  /// L'inverse est normal : alcool et fibres comptent sans être des macros.
  bool get exceedsCalories =>
      4 * protein + 4 * carbohydrates + 9 * fat > calories * 1.3 + 20;

  // Additionne deux ensembles de macros. Une fibre inconnue rend la somme
  // inconnue : on ne sous-estime pas silencieusement le total.
  Macros operator +(Macros other) {
    return Macros(
      calories: calories + other.calories,
      protein: protein + other.protein,
      carbohydrates: carbohydrates + other.carbohydrates,
      fat: fat + other.fat,
      fiber: fiber == null || other.fiber == null
          ? null
          : fiber! + other.fiber!,
    );
  }

  // Multiplie les macros par une quantité.
  Macros operator *(double multiplier) {
    return Macros(
      calories: calories * multiplier,
      protein: protein * multiplier,
      carbohydrates: carbohydrates * multiplier,
      fat: fat * multiplier,
      fiber: fiber == null ? null : fiber! * multiplier,
    );
  }
}
