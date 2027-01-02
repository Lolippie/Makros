import 'package:drift/drift.dart';
import 'package:makros_models/models.dart';

import 'converters.dart';

/// Métadonnées de synchronisation (hors ligne d'abord, puis Supabase) :
/// - identifiants générés côté client (UUID) ;
/// - [deletedAt] : suppression logique, propagée à la synchronisation ;
/// - [version] : incrémentée à chaque écriture locale, pour détecter
///   les conflits.
mixin SyncColumns on Table {
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
}

/// Valeurs nutritionnelles pour 100 g / 100 ml. Les fibres et nutriments
/// secondaires sont nullables : inconnu n'est jamais 0.
mixin NutritionColumns on Table {
  RealColumn get calories => real()();
  RealColumn get protein => real()();
  RealColumn get carbohydrates => real()();
  RealColumn get fat => real()();
  RealColumn get fiber => real().nullable()();
}

/// Ingrédient avec copie figée des valeurs de l'aliment.
mixin FoodSnapshotColumns on Table implements NutritionColumns {
  TextColumn get foodId => text()();
  TextColumn get foodName => text()();
  TextColumn get nutritionBasis => textEnum<NutritionBasis>()();
  RealColumn get quantity => real()();
  TextColumn get unit => textEnum<QuantityUnit>()();
  RealColumn get servingSize => real().nullable()();
  IntColumn get position => integer()();

  // Nutriments secondaires pour 100 g ou 100 ml (copie figée), v14.
  RealColumn get sugars => real().nullable()();
  RealColumn get saturatedFat => real().nullable()();
  RealColumn get salt => real().nullable()();
}

@DataClassName('UserProfileRow')
class UserProfiles extends Table with SyncColumns {
  TextColumn get userId => text()();
  TextColumn get birthDate => text().map(const CivilDayConverter())();
  RealColumn get heightCm => real()();
  TextColumn get gender => textEnum<Gender>()();
  TextColumn get activityLevel => textEnum<ActivityLevel>()();
  BoolColumn get pregnantOrBreastfeeding =>
      boolean().withDefault(const Constant(false))();
  RealColumn get maintenanceKcal => real().nullable()();
  BoolColumn get variesWithSport =>
      boolean().withDefault(const Constant(true))();
  TextColumn get firstName => text().nullable()();
  TextColumn get lastName => text().nullable()();

  @override
  Set<Column> get primaryKey => {userId};
}

@DataClassName('UserGoalRow')
class UserGoals extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get type => textEnum<GoalType>()();
  RealColumn get targetWeight => real().nullable()();
  RealColumn get targetBodyFatPercentage => real().nullable()();
  TextColumn get targetBodyFatMeasurementMethod => text().nullable()();
  BoolColumn get targetWeightAchieved =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get targetBodyFatPercentageAchieved =>
      boolean().withDefault(const Constant(false))();
  TextColumn get targetWeightAchievedAt =>
      text().map(const CivilDayConverter()).nullable()();
  TextColumn get targetBodyFatPercentageAchievedAt =>
      text().map(const CivilDayConverter()).nullable()();
  TextColumn get startDate => text().map(const CivilDayConverter())();
  TextColumn get endDate => text().map(const CivilDayConverter()).nullable()();
  RealColumn get calorieAdjustmentPercentage => real().nullable()();
  RealColumn get proteinGramsPerKg => real().nullable()();
  RealColumn get fatGramsPerKg => real().nullable()();
  TextColumn get dietBreakStartDate =>
      text().map(const CivilDayConverter()).nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('NutritionTransitionRow')
class NutritionTransitions extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get userGoalId => text().references(UserGoals, #id)();
  RealColumn get startingCalories => real()();
  RealColumn get targetCalories => real()();
  RealColumn get stepCalories => real()();
  IntColumn get stepDurationDays => integer()();
  TextColumn get startDate => text().map(const CivilDayConverter())();
  TextColumn get status => textEnum<NutritionTransitionStatus>()();
  TextColumn get completedAt =>
      text().map(const CivilDayConverter()).nullable()();
  TextColumn get cancelledAt =>
      text().map(const CivilDayConverter()).nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('WeightEntryRow')
@TableIndex(name: 'weight_by_user_date', columns: {#userId, #measuredAt})
class WeightEntries extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  RealColumn get weightKg => real()();
  DateTimeColumn get measuredAt => dateTime()();
  TextColumn get notes => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('BodyFatEntryRow')
@TableIndex(name: 'body_fat_by_user_date', columns: {#userId, #measuredAt})
class BodyFatEntries extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  RealColumn get percentage => real()();
  DateTimeColumn get measuredAt => dateTime()();
  TextColumn get measurementMethod => text().nullable()();
  TextColumn get notes => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('MuscleMassEntryRow')
class MuscleMassEntries extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  RealColumn get value => real()();
  TextColumn get unit =>
      textEnum<MuscleMassUnit>().withDefault(const Constant('percent'))();
  DateTimeColumn get measuredAt => dateTime()();
  TextColumn get measurementMethod => text().nullable()();
  TextColumn get notes => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Aliments : personnels (userId renseigné) ou cache Open Food Facts
/// (userId null, [source] = openFoodFacts).
@DataClassName('FoodRow')
@TableIndex(name: 'food_by_barcode', columns: {#barcode})
class Foods extends Table with SyncColumns, NutritionColumns {
  TextColumn get id => text()();
  TextColumn get userId => text().nullable()();
  TextColumn get name => text()();
  TextColumn get barcode => text().nullable()();
  TextColumn get imageUrl => text().nullable()();
  TextColumn get nutritionBasis => textEnum<NutritionBasis>()();
  RealColumn get servingSize => real().nullable()();
  TextColumn get foodCategory => textEnum<FoodCategory>().nullable()();
  TextColumn get source => text().withDefault(const Constant('manual'))();
  // Nutriments secondaires (repères du tableau de bord).
  RealColumn get sugars => real().nullable()();
  RealColumn get saturatedFat => real().nullable()();
  RealColumn get salt => real().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('MealRow')
@TableIndex(name: 'meal_by_user_date', columns: {#userId, #date})
class Meals extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get date => text().map(const CivilDayConverter())();
  TextColumn get type => textEnum<MealType>()();
  TextColumn get recipeId => text().nullable()();
  TextColumn get name => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('MealItemRow')
class MealItems extends Table
    with SyncColumns, NutritionColumns, FoodSnapshotColumns {
  TextColumn get id => text()();
  TextColumn get mealId => text().references(Meals, #id)();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('RecipeRow')
class Recipes extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  IntColumn get servings => integer().withDefault(const Constant(1))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('RecipeIngredientRow')
class RecipeIngredients extends Table
    with SyncColumns, NutritionColumns, FoodSnapshotColumns {
  TextColumn get id => text()();
  TextColumn get recipeId => text().references(Recipes, #id)();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('RecipeStepRow')
class RecipeSteps extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get recipeId => text().references(Recipes, #id)();
  IntColumn get position => integer()();
  TextColumn get description => text()();
  IntColumn get durationMinutes => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('WeekPlanRow')
class WeekPlans extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get weekStart => text().map(const CivilDayConverter())();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
    {userId, weekStart},
  ];
}

@DataClassName('PlannedDayRow')
class PlannedDays extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get weekPlanId => text().references(WeekPlans, #id)();
  TextColumn get date => text().map(const CivilDayConverter())();
  TextColumn get notes => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
    {weekPlanId, date},
  ];
}

@DataClassName('PlannedSessionRow')
class PlannedSessions extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get plannedDayId => text().references(PlannedDays, #id)();
  IntColumn get position => integer()();
  TextColumn get sportType => textEnum<SportType>()();
  TextColumn get intensity => textEnum<ActivityIntensity>()();
  IntColumn get durationMinutes => integer()();
  TextColumn get name => text().nullable()();
  TextColumn get notes => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cible figée d'un jour (une ligne par utilisateur et jour civil).
/// Macros nulles pour un jour invalide (règle A2).
@DataClassName('DailyTargetSnapshotRow')
class DailyTargetSnapshots extends Table with SyncColumns {
  TextColumn get userId => text()();
  TextColumn get date => text().map(const CivilDayConverter())();
  TextColumn get feasibility => textEnum<TargetFeasibility>()();
  RealColumn get caloriesKcal => real()();
  RealColumn get protein => real().nullable()();
  RealColumn get carbohydrates => real().nullable()();
  RealColumn get fat => real().nullable()();
  RealColumn get fiber => real().nullable()();
  RealColumn get referenceCaloriesKcal => real()();
  RealColumn get exerciseCaloriesKcal => real()();
  TextColumn get calculationVersion => text()();
  DateTimeColumn get computedAt => dateTime()();
  TextColumn get goalId => text().nullable()();
  TextColumn get weekPlanId => text().nullable()();

  /// Poids (kg) ayant servi au calcul : tendance des pesées. Null pour les
  /// cibles calculées avant le schéma v10.
  RealColumn get weightKg => real().nullable()();

  @override
  Set<Column> get primaryKey => {userId, date};
}

/// État de synchronisation par table (local uniquement, jamais synchronisé).
@DataClassName('SyncCursorRow')
class SyncCursors extends Table {
  TextColumn get tableName_ => text().named('table_name')();

  /// Horodatage local du dernier envoi réussi : les lignes modifiées
  /// depuis sont à renvoyer.
  DateTimeColumn get pushedAt => dateTime().nullable()();

  /// Dernier server_updated_at reçu : curseur de réception.
  DateTimeColumn get pulledCursor => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {tableName_};
}

/// Journée déclarée traitée sans repas (une ligne par utilisateur et jour).
@DataClassName('DailyValidationRow')
class DailyValidations extends Table with SyncColumns {
  TextColumn get userId => text()();
  TextColumn get date => text().map(const CivilDayConverter())();
  BoolColumn get manuallyValidated =>
      boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {userId, date};
}

/// Repas prévus (MEAL-06) : date + type de repas, recette et/ou aliments
/// libres. [eatenMealId] : repas du journal créé par « marquer comme mangé ».
@DataClassName('PlannedMealRow')
@TableIndex(name: 'planned_meal_by_user_date', columns: {#userId, #date})
class PlannedMeals extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get date => text().map(const CivilDayConverter())();
  TextColumn get type => textEnum<MealType>()();
  TextColumn get name => text().nullable()();
  TextColumn get recipeId => text().nullable()();
  RealColumn get recipeServings => real().nullable()();
  TextColumn get eatenMealId => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Aliments libres d'un repas prévu (copies figées).
@DataClassName('PlannedMealItemRow')
class PlannedMealItems extends Table
    with SyncColumns, NutritionColumns, FoodSnapshotColumns {
  TextColumn get id => text()();
  TextColumn get plannedMealId => text().references(PlannedMeals, #id)();

  @override
  Set<Column> get primaryKey => {id};
}

/// Garde-manger : aliments disponibles, quantité facultative (jamais
/// décomptée), valeurs nutritionnelles figées.
@DataClassName('PantryItemRow')
class PantryItems extends Table with SyncColumns, NutritionColumns {
  TextColumn get userId => text()();
  TextColumn get foodId => text()();
  TextColumn get foodName => text()();
  TextColumn get nutritionBasis => textEnum<NutritionBasis>()();
  RealColumn get servingSize => real().nullable()();
  TextColumn get unit => textEnum<QuantityUnit>()();
  RealColumn get availableQuantity => real().nullable()();

  /// Même aliment ajouté sur deux appareils : une seule ligne, départagée
  /// par la synchronisation (dernière écriture gagnante).
  @override
  Set<Column> get primaryKey => {userId, foodId};
}

/// Préférences alimentaires (USR-04), une ligne par utilisateur.
@DataClassName('MealPreferencesRow')
class MealPreferencesTable extends Table with SyncColumns {
  @override
  String get tableName => 'meal_preferences';

  TextColumn get userId => text()();
  TextColumn get diet => textEnum<Diet>()();
  TextColumn get allergies => text().map(const StringListConverter())();
  TextColumn get exclusions => text().map(const StringListConverter())();
  TextColumn get likes => text().map(const StringListConverter())();
  IntColumn get maxPrepMinutes => integer().nullable()();
  TextColumn get equipment => text().map(const StringListConverter())();
  IntColumn get servingsPerMeal => integer().withDefault(const Constant(1))();
  TextColumn get budget => textEnum<FoodBudget>().nullable()();

  @override
  Set<Column> get primaryKey => {userId};
}

/// Listes de courses (SHOP-01). Période renseignée si la liste est générée
/// depuis les repas prévus.
@DataClassName('ShoppingListRow')
class ShoppingLists extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  TextColumn get fromDate => text().map(const CivilDayConverter()).nullable()();
  TextColumn get toDate => text().map(const CivilDayConverter()).nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Articles d'une liste (SHOP-02). Valeurs nutritionnelles figées si
/// l'article est relié à un aliment, toutes nulles sinon.
@DataClassName('ShoppingItemRow')
class ShoppingItems extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get shoppingListId => text().references(ShoppingLists, #id)();
  IntColumn get position => integer()();
  TextColumn get foodId => text().nullable()();
  TextColumn get name => text()();
  TextColumn get nutritionBasis => textEnum<NutritionBasis>()();
  RealColumn get calories => real().nullable()();
  RealColumn get protein => real().nullable()();
  RealColumn get carbohydrates => real().nullable()();
  RealColumn get fat => real().nullable()();
  RealColumn get fiber => real().nullable()();
  RealColumn get servingSize => real().nullable()();
  RealColumn get quantity => real().nullable()();
  TextColumn get unit => textEnum<QuantityUnit>().nullable()();
  TextColumn get store => text().nullable()();
  TextColumn get status => textEnum<ShoppingItemStatus>()();
  DateTimeColumn get addedToPantryAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Aliments favoris (FOOD-04), copie figée de la fiche.
@DataClassName('FavoriteFoodRow')
class FavoriteFoods extends Table with SyncColumns, NutritionColumns {
  TextColumn get userId => text()();
  TextColumn get foodId => text()();
  TextColumn get foodName => text()();
  TextColumn get nutritionBasis => textEnum<NutritionBasis>()();
  RealColumn get servingSize => real().nullable()();

  @override
  Set<Column> get primaryKey => {userId, foodId};
}

/// Recettes favorites (MEAL-04).
@DataClassName('FavoriteRecipeRow')
class FavoriteRecipes extends Table with SyncColumns {
  TextColumn get userId => text()();
  TextColumn get recipeId => text()();

  @override
  Set<Column> get primaryKey => {userId, recipeId};
}

/// Mensurations (BODY-08), une ligne par tour mesuré, en cm.
@DataClassName('BodyMeasurementRow')
class BodyMeasurements extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get type => textEnum<BodyMeasurementType>()();
  RealColumn get centimeters => real()();
  DateTimeColumn get measuredAt => dateTime()();
  TextColumn get notes => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Séances de musculation réalisées (suivi des charges, décisions du
/// 20 décembre 2026). [plannedSessionId] : simple référence facultative à
/// la séance prévue, sans clé étrangère (le planning peut être remplacé).
@DataClassName('WorkoutRow')
@TableIndex(name: 'workout_by_user_date', columns: {#userId, #date})
class Workouts extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get date => text().map(const CivilDayConverter())();
  TextColumn get plannedSessionId => text().nullable()();
  TextColumn get name => text().nullable()();
  TextColumn get notes => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Séries d'une séance : exercice, répétitions, charge (kg), ressenti.
@DataClassName('WorkoutSetRow')
class WorkoutSets extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get workoutId => text().references(Workouts, #id)();
  IntColumn get position => integer()();
  TextColumn get exercise => text()();
  IntColumn get reps => integer()();
  RealColumn get weightKg => real()();
  RealColumn get rpe => real().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Accords datés et versionnés (avertissement médical) : une ligne par
/// utilisateur et type de texte. `text_version` : version du texte
/// accepté (`version` est la colonne de synchronisation).
@DataClassName('UserConsentRow')
class UserConsents extends Table with SyncColumns {
  TextColumn get userId => text()();
  TextColumn get kind => textEnum<ConsentKind>()();
  IntColumn get textVersion => integer()();
  DateTimeColumn get acceptedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {userId, kind};
}

/// Réglages du suivi des charges : une ligne par utilisateur et exercice
/// (`exercise_key` : nom en minuscules, vide pour les réglages généraux).
/// Un champ null hérite du niveau au-dessus.
@DataClassName('ExerciseSettingsRow')
class ExerciseSettingsTable extends Table with SyncColumns {
  @override
  String get tableName => 'exercise_settings';

  TextColumn get userId => text()();
  TextColumn get exerciseKey => text()();
  TextColumn get exercise => text().nullable()();
  IntColumn get restSeconds => integer().nullable()();
  IntColumn get bestPeriodDays => integer().nullable()();
  TextColumn get metric => textEnum<StrengthMetric>().nullable()();

  /// Nouveau nom de l'exercice après un renommage ou une fusion : appliqué
  /// aux prochains imports.
  TextColumn get renamedTo => text().nullable()();

  @override
  Set<Column> get primaryKey => {userId, exerciseKey};
}
