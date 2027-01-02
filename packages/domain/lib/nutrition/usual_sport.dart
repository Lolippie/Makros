import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

/// Sport de la semaine habituelle : même durée et même effort chaque jour
/// indiqué.
class UsualSport {
  const UsualSport({
    required this.sportType,
    required this.intensity,
    required this.durationMinutes,
    required this.weekdays,
  });

  final SportType sportType;
  final ActivityIntensity intensity;
  final int durationMinutes;

  /// De [DateTime.monday] à [DateTime.sunday], triés.
  final List<int> weekdays;

  int get weeklyMinutes => durationMinutes * weekdays.length;
}

/// Regroupe les séances identiques de [days]. Deux séances identiques le même
/// jour donnent deux sports.
List<UsualSport> usualSportsOf(List<PlannedActiveDay> days) {
  final groups = <(SportType, ActivityIntensity, int, int), List<int>>{};
  for (final day in [...days]..sort((a, b) => a.date.compareTo(b.date))) {
    final seen = <(SportType, ActivityIntensity, int), int>{};
    for (final s in day.sessions) {
      final key = (s.sportType, s.intensity, s.durationMinutes);
      final rank = seen[key] = (seen[key] ?? 0) + 1;
      groups
          .putIfAbsent((key.$1, key.$2, key.$3, rank), () => [])
          .add(day.date.weekday);
    }
  }
  return [
    for (final MapEntry(:key, :value) in groups.entries)
      UsualSport(
        sportType: key.$1,
        intensity: key.$2,
        durationMinutes: key.$3,
        weekdays: value,
      ),
  ];
}

/// Journées de la semaine du lundi [weekStart] pour ces sports.
List<PlannedActiveDay> usualWeekDays(
  List<UsualSport> sports, {
  required DateTime weekStart,
  required String weekPlanId,
  required String Function() newId,
}) => [
  for (var i = 0; i < 7; i++)
    if (sports.any((s) => s.weekdays.contains(i + 1)))
      PlannedActiveDay(
        id: newId(),
        weekPlanId: weekPlanId,
        date: civilDay(weekStart).add(Duration(days: i)),
        sessions: [
          for (final s in sports)
            if (s.weekdays.contains(i + 1))
              PlannedSession(
                id: newId(),
                sportType: s.sportType,
                intensity: s.intensity,
                durationMinutes: s.durationMinutes,
              ),
        ],
      ),
];

/// Séances de [source] replacées dans la semaine du lundi [weekStart] : une
/// semaine non planifiée reprend la dernière semaine connue.
List<PlannedActiveDay> repeatedWeekDays(WeekPlan source, DateTime weekStart) {
  final shift = civilDay(weekStart).difference(civilDay(source.weekStart));
  return [
    for (final day in source.days)
      PlannedActiveDay(
        id: day.id,
        weekPlanId: day.weekPlanId,
        date: civilDay(day.date).add(shift),
        sessions: day.sessions,
      ),
  ];
}
