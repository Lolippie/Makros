import '../alimentation/macros.dart';
import 'sport_type.dart';

enum ActivityIntensity { low, moderate, high }

/// Séance de sport prévue. Tous les champs utiles au calcul énergétique
/// sont obligatoires : une séance incomplète n'est pas représentable.
class PlannedSession {
  final String id;
  final SportType sportType;
  final ActivityIntensity intensity;
  final int durationMinutes;

  /// Libellé libre (ex. « Jambes », « Footing »).
  final String? name;
  final String? notes;

  const PlannedSession({
    required this.id,
    required this.sportType,
    required this.intensity,
    required this.durationMinutes,
    this.name,
    this.notes,
  });
}

/// Journée planifiée, avec zéro, une ou plusieurs séances (NUT-08).
/// La dépense sportive du jour est la somme de ses séances.
class PlannedActiveDay {
  final String id;
  final String weekPlanId;

  final DateTime date;
  final List<PlannedSession> sessions;

  final Macros? targetMacros;

  final String? notes;

  const PlannedActiveDay({
    required this.id,
    required this.weekPlanId,
    required this.date,
    this.sessions = const [],
    this.targetMacros,
    this.notes,
  });

  bool get hasActivity => sessions.isNotEmpty;

  int get totalDurationMinutes =>
      sessions.fold(0, (total, session) => total + session.durationMinutes);
}
