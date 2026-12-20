/// API publique du moteur métier Makros (services purs, sans I/O).
library;

export 'dashboard/dashboard.dart';
export 'dashboard/secondary_intake.dart';
export 'favorites/quick_add.dart';
export 'ai/meal_assembly.dart';
export 'ai/meal_prompt.dart';
export 'ai/meal_response.dart';

// Nutrition
export 'shopping/food_alternatives.dart';
export 'shopping/shopping_needs.dart';
export 'strength/strength_progress.dart';
export 'nutrition/config/daily_nutrition_config.dart';
export 'nutrition/config/macro_calculation_config.dart';
export 'nutrition/config/nutrition_calculation_config.dart';
export 'nutrition/config/nutrition_target_distribution_config.dart';
export 'nutrition/config/secondary_nutrition_config.dart';
export 'nutrition/daily_nutrition_day_status.dart';
export 'nutrition/daily_nutrition_goal_evaluator.dart';
export 'nutrition/daily_nutrition_service.dart';
export 'nutrition/daily_target_snapshots.dart';
export 'nutrition/exceptions/daily_nutrition_exception.dart';
export 'nutrition/macro_calculator_service.dart';
export 'nutrition/nutrition_calculator_service.dart';
export 'nutrition/nutrition_calendar.dart';
export 'nutrition/nutrition_macros_validator.dart';
export 'nutrition/nutrition_planning_service.dart';
export 'nutrition/nutrition_recommendation_service.dart';
export 'nutrition/nutrition_target_distribution_service.dart';
export 'nutrition/nutrition_transition_service.dart';
export 'nutrition/planned_meals.dart';
export 'nutrition/feasible_recipes.dart';
export 'nutrition/quantity_solver.dart';
export 'nutrition/results/daily_nutrition_result.dart';
export 'nutrition/results/macro_calculation_result.dart';
export 'nutrition/results/nutrition_calculation_result.dart';
export 'nutrition/results/nutrition_planning_result.dart';
export 'nutrition/results/nutrition_target_distribution_result.dart';
export 'nutrition/results/nutrition_transition_result.dart';
export 'nutrition/results/weekly_nutrition_result.dart';
export 'nutrition/secondary_nutrition_service.dart';
export 'nutrition/transition_proposal.dart';
export 'nutrition/week_plan_copy.dart';
export 'nutrition/weekly_nutrition_service.dart';

// Progression corporelle
export 'progress/body_fat_goal_progress_service.dart';
export 'progress/body_fat_progress_service.dart';
export 'progress/body_trend.dart';
export 'progress/diet_break.dart';
export 'progress/measured_expenditure.dart';
export 'progress/weight_projection.dart';
export 'progress/config/body_fat_progress_config.dart';
export 'progress/config/weight_progress_config.dart';
export 'progress/exceptions/body_fat_progress_exception.dart';
export 'progress/exceptions/goal_progress_exception.dart';
export 'progress/exceptions/weight_progress_exception.dart';
export 'progress/goal_progress_service.dart';
export 'progress/results/body_fat_goal_progress_result.dart';
export 'progress/results/body_fat_progress_result.dart';
export 'progress/results/goal_progress_result.dart';
export 'progress/results/user_goal_progress_result.dart';
export 'progress/results/weight_progress_result.dart';
export 'progress/user_goal_progress_service.dart';
export 'progress/weight_progress_service.dart';
