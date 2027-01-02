import 'package:drift/drift.dart';
import 'package:makros_models/models.dart';

import 'converters.dart';
import 'tables.dart';

part 'makros_database.g.dart';

@DriftDatabase(
  tables: [
    UserProfiles,
    UserGoals,
    NutritionTransitions,
    WeightEntries,
    BodyFatEntries,
    MuscleMassEntries,
    Foods,
    Meals,
    MealItems,
    Recipes,
    RecipeIngredients,
    RecipeSteps,
    WeekPlans,
    PlannedDays,
    PlannedSessions,
    DailyValidations,
    DailyTargetSnapshots,
    PlannedMeals,
    PlannedMealItems,
    PantryItems,
    MealPreferencesTable,
    ShoppingLists,
    ShoppingItems,
    FavoriteFoods,
    FavoriteRecipes,
    BodyMeasurements,
    Workouts,
    WorkoutSets,
    UserConsents,
    ExerciseSettingsTable,
    SyncCursors,
  ],
)
class MakrosDatabase extends _$MakrosDatabase {
  /// [executor] : `NativeDatabase` sur Android/desktop, base en mémoire
  /// dans les tests. Le Web lit Supabase directement (pas de Drift).
  MakrosDatabase(super.executor);

  @override
  /// v1 : schéma initial (F3). v2 : curseurs de synchronisation (F11).
  /// v3 : cibles du jour figées. v4 : repas prévus. v5 : garde-manger.
  /// v6 : préférences alimentaires. v7 : listes de courses.
  /// v8 : favoris. v9 : masse musculaire en % ou kg, mensurations.
  /// v10 : poids des cibles. v11 : grossesse ou allaitement, diet break.
  /// v12 : séances de musculation (suivi des charges).
  /// v13 : accords datés et versionnés (avertissement médical).
  /// v14 : sucres, graisses saturées et sel figés dans les ingrédients.
  /// v15 : réglages du suivi des charges. v16 : exercices renommés.
  /// v17 : maintien indiqué, cible égale ou variable, macros choisies.
  @override
  int get schemaVersion => 17;

  /// Tables synchronisées avec Supabase, dans un ordre compatible avec les
  /// clés étrangères (parents avant enfants).
  List<TableInfo<Table, Object?>> get syncedTables =>
      allTables.where((t) => t != syncCursors).toList(growable: false);

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.createTable(syncCursors);
      if (from < 3) await m.createTable(dailyTargetSnapshots);
      if (from < 4) {
        await m.createTable(plannedMeals);
        await m.createTable(plannedMealItems);
        await m.createIndex(plannedMealByUserDate);
      }
      if (from < 5) {
        await m.createTable(pantryItems);
      }
      if (from < 6) {
        await m.createTable(mealPreferencesTable);
      }
      if (from < 7) {
        await m.createTable(shoppingLists);
        await m.createTable(shoppingItems);
      }
      if (from < 8) {
        await m.createTable(favoriteFoods);
        await m.createTable(favoriteRecipes);
      }
      if (from < 9) {
        await m.renameColumn(
          muscleMassEntries,
          'percentage',
          muscleMassEntries.value,
        );
        await m.addColumn(muscleMassEntries, muscleMassEntries.unit);
        await m.createTable(bodyMeasurements);
      }
      // Avant la v3, la table est créée plus haut avec la colonne.
      if (from >= 3 && from < 10) {
        await m.addColumn(dailyTargetSnapshots, dailyTargetSnapshots.weightKg);
      }
      if (from < 11) {
        await m.addColumn(userProfiles, userProfiles.pregnantOrBreastfeeding);
        await m.addColumn(userGoals, userGoals.dietBreakStartDate);
      }
      if (from < 12) {
        await m.createTable(workouts);
        await m.createTable(workoutSets);
        await m.createIndex(workoutByUserDate);
      }
      if (from < 13) await m.createTable(userConsents);
      if (from < 14) {
        await m.addColumn(mealItems, mealItems.sugars);
        await m.addColumn(mealItems, mealItems.saturatedFat);
        await m.addColumn(mealItems, mealItems.salt);
        await m.addColumn(recipeIngredients, recipeIngredients.sugars);
        await m.addColumn(recipeIngredients, recipeIngredients.saturatedFat);
        await m.addColumn(recipeIngredients, recipeIngredients.salt);
        // Créée en v4 avec toutes ses colonnes si la base était plus ancienne.
        if (from >= 4) {
          await m.addColumn(plannedMealItems, plannedMealItems.sugars);
          await m.addColumn(plannedMealItems, plannedMealItems.saturatedFat);
          await m.addColumn(plannedMealItems, plannedMealItems.salt);
        }
      }
      if (from < 15) await m.createTable(exerciseSettingsTable);
      if (from == 15) {
        await m.addColumn(
          exerciseSettingsTable,
          exerciseSettingsTable.renamedTo,
        );
      }
      if (from < 17) {
        await m.addColumn(userProfiles, userProfiles.maintenanceKcal);
        await m.addColumn(userProfiles, userProfiles.variesWithSport);
        await m.addColumn(userGoals, userGoals.proteinGramsPerKg);
        await m.addColumn(userGoals, userGoals.fatGramsPerKg);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
