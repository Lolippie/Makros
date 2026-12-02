import 'package:makros_core/makros_core.dart';

import 'daily_nutrition_day_status.dart';

/// Statut temporel d'un jour civil au regard du jour civil de référence.
DailyNutritionDayStatus dayStatusFor(DateTime day, DateTime today) {
  final normalizedDay = civilDay(day);
  final normalizedToday = civilDay(today);
  if (normalizedDay.isAfter(normalizedToday)) {
    return DailyNutritionDayStatus.upcoming;
  }
  if (normalizedDay.isBefore(normalizedToday)) {
    return DailyNutritionDayStatus.completed;
  }
  return DailyNutritionDayStatus.inProgress;
}

/// Libellé ISO court pour un jour civil (AAAA-MM-JJ).
String dayLabel(DateTime date) =>
    civilDay(date).toIso8601String().substring(0, 10);
