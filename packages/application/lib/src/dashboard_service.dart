import 'package:makros_core/makros_core.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

class Dashboard {
  const Dashboard({
    required this.from,
    required this.to,
    required this.nutrition,
    required this.body,
    required this.secondary,
  });

  /// Période résumée, jours civils inclus (jusqu'à hier).
  final DateTime from;
  final DateTime to;
  final NutritionDashboard nutrition;
  final BodyDashboard body;

  /// Sel, sucres, graisses saturées et fibres en moyenne (U15), sans
  /// jugement, avec la part des calories couverte.
  final SecondaryIntakeSummary secondary;
}

/// Tableau de bord (BODY-07) : nutrition et corps sur les [days] derniers
/// jours, jusqu'à hier inclus (aujourd'hui est encore en cours).
class DashboardService {
  DashboardService({
    required this.targets,
    required this.meals,
    required this.measurements,
    this.nutrition = const DailyNutritionService(),
  });

  final DailyTargetRepository targets;
  final MealRepository meals;
  final MeasurementRepository measurements;
  final DailyNutritionService nutrition;

  /// Périodes proposées à l'écran.
  static const periods = [7, 30, 90];

  /// [today] : jour civil local de l'utilisateur.
  Future<Dashboard> build(
    String userId, {
    required DateTime today,
    int days = 7,
  }) async {
    if (days <= 0) throw ArgumentError.value(days, 'days');
    final day = civilDay(today);
    final to = day.subtract(const Duration(days: 1));
    final from = day.subtract(Duration(days: days));

    final snapshots = {
      for (final s in await targets.targetsBetween(userId, from, to)) s.date: s,
    };
    final periodMeals = await meals.mealsBetween(userId, from, to);
    final byDay = <DateTime, List<Meal>>{};
    for (final m in periodMeals) {
      (byDay[civilDay(m.date)] ??= []).add(m);
    }
    final results = <DailyNutritionResult>[];
    for (var d = from; !d.isAfter(to); d = d.add(const Duration(days: 1))) {
      results.add(
        nutrition.calculate(
          userId: userId,
          date: d,
          meals: byDay[d] ?? const [],
          fallbackTarget: snapshots[d]?.target,
          asOf: day,
          manualValidation: await meals.manualValidation(userId, d),
        ),
      );
    }

    final period = Duration(days: days);
    return Dashboard(
      from: from,
      to: to,
      nutrition: nutritionDashboard(results),
      body: bodyDashboard(
        weights: await measurements.weights(userId),
        bodyFat: await measurements.bodyFat(userId),
        muscleMass: await measurements.muscleMass(userId),
        measurements: await measurements.bodyMeasurements(
          userId,
          type: BodyMeasurementType.waist,
        ),
        period: period,
      ),
      secondary: secondaryIntake(meals: periodMeals),
    );
  }
}
