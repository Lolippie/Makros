/// Journée déclarée « traitée » sans aucun repas enregistré.
/// Ce n'est PAS une réussite : aucun apport ni verdict nutritionnel n'est
/// inventé. La journée compte dans la couverture, pas dans le taux de réussite.
/// Révoquée dès qu'un repas est ajouté pour ce jour.
/// À conserver par utilisateur et par jour civil dans le stockage applicatif.
class DailyNutritionValidation {
  final String userId;
  final DateTime date;
  final bool manuallyValidated;

  const DailyNutritionValidation({
    required this.userId,
    required this.date,
    this.manuallyValidated = false,
  });
}
