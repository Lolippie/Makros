/// Couche data de Makros : base locale Drift (hors ligne d'abord),
/// repositories, synchronisation Supabase, Open Food Facts et droits RGPD.
library;

export 'src/database/converters.dart' show formatCivilDay;
export 'src/ai/gemini_client.dart';
export 'src/ai/meal_ai_client.dart'
    show
        MealAiClient,
        AiProvider,
        AiFailure,
        AiProviderException,
        aiRequestTimeout;
export 'src/ai/openrouter_client.dart';
export 'src/database/makros_database.dart';
export 'src/fit/fit_strength_file.dart' hide fitCrc;
export 'src/open_food_facts/off_product.dart';
export 'src/open_food_facts/open_food_facts_client.dart';
export 'src/open_food_facts/open_food_facts_service.dart';
export 'src/open_food_facts/search_ranking.dart';
export 'src/privacy/privacy_service.dart';
export 'src/repositories/consent_repository.dart';
export 'src/repositories/daily_target_repository.dart';
export 'src/repositories/exercise_settings_repository.dart';
export 'src/repositories/favorite_repository.dart';
export 'src/repositories/food_repository.dart';
export 'src/repositories/meal_repository.dart';
export 'src/repositories/measurement_repository.dart';
export 'src/repositories/pantry_repository.dart';
export 'src/repositories/planned_meal_repository.dart';
export 'src/repositories/preferences_repository.dart';
export 'src/repositories/profile_repository.dart';
export 'src/repositories/recipe_repository.dart';
export 'src/repositories/shopping_repository.dart';
export 'src/repositories/transition_repository.dart';
export 'src/repositories/workout_repository.dart';
export 'src/sync/in_memory_remote_store.dart';
export 'src/sync/remote_store.dart';
export 'src/sync/supabase_remote_store.dart';
export 'src/sync/sync_engine.dart';
export 'src/repositories/week_plan_repository.dart';
export 'src/repositories/repository_support.dart'
    show Clock, systemClock, ConcurrentModificationException, Versioned;
