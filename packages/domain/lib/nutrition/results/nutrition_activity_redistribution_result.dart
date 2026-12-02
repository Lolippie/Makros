import 'package:makros_models/models.dart';
import 'macro_calculation_result.dart';

enum ActivityRedistributionLimitReason { none, minimumCalories, dailyLimit }

class ActivityRedistributionDay {
  ActivityRedistributionDay({
    required this.date,
    required this.referenceCalories,
    required this.plannedCalories,
    required this.activityScore,
    required this.macroStatus,
    required this.targetMacros,
    required List<MacroCalculationIssue> macroIssues,
  }) : macroIssues = List<MacroCalculationIssue>.unmodifiable(macroIssues);
  final DateTime date;
  final double referenceCalories;
  final double plannedCalories;
  final double activityScore;
  final MacroCalculationStatus macroStatus;
  final Macros? targetMacros;
  final List<MacroCalculationIssue> macroIssues;
  double get calorieAdjustment => plannedCalories - referenceCalories;
}

class NutritionActivityRedistributionResult {
  NutritionActivityRedistributionResult({
    required List<ActivityRedistributionDay> days,
    required this.totalReferenceCalories,
    required this.totalPlannedCalories,
    required this.requestedScale,
    required this.appliedScale,
    required this.redistributionLimitedBy,
    required this.limitingDate,
  }) : days = List<ActivityRedistributionDay>.unmodifiable(days);
  final List<ActivityRedistributionDay> days;
  final double totalReferenceCalories;
  final double totalPlannedCalories;
  final double requestedScale;
  final double appliedScale;
  final ActivityRedistributionLimitReason redistributionLimitedBy;
  final DateTime? limitingDate;
  bool get hasInvalidMacros =>
      days.any((d) => d.macroStatus == MacroCalculationStatus.invalid);
}
