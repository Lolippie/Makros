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
  ],
)
class MakrosDatabase extends _$MakrosDatabase {
  /// [executor] : `NativeDatabase` sur Android/desktop, base en mémoire
  /// dans les tests. Le Web lit Supabase directement (pas de Drift).
  MakrosDatabase(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
