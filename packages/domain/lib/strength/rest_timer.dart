/// Chrono de repos entre deux séries. Immuable : calculé depuis l'heure de
/// fin, donc juste même si l'app passe en arrière-plan ou est relancée.
/// L'affichage et la notification sont à la charge de l'app.
class RestTimer {
  const RestTimer._({required this.duration, this.endsAt, this.pausedLeft});

  /// Démarre un repos de [duration] à [now].
  factory RestTimer.start(Duration duration, {required DateTime now}) {
    if (duration <= Duration.zero) {
      throw ArgumentError.value(duration, 'duration', 'doit être positive');
    }
    return RestTimer._(duration: duration, endsAt: now.toUtc().add(duration));
  }

  /// Durée prévue, ajustements compris.
  final Duration duration;

  /// Fin prévue (UTC), pour programmer la notification ; null en pause.
  final DateTime? endsAt;

  /// Temps restant figé pendant une pause.
  final Duration? pausedLeft;

  bool get isPaused => pausedLeft != null;

  /// Temps restant, jamais négatif.
  Duration remaining(DateTime now) {
    final left = pausedLeft ?? endsAt!.difference(now.toUtc());
    return left.isNegative ? Duration.zero : left;
  }

  bool isOver(DateTime now) => remaining(now) == Duration.zero;

  RestTimer pause({required DateTime now}) => isPaused
      ? this
      : RestTimer._(duration: duration, pausedLeft: remaining(now));

  RestTimer resume({required DateTime now}) => switch (pausedLeft) {
    null => this,
    final left => RestTimer._(
      duration: duration,
      endsAt: now.toUtc().add(left),
    ),
  };

  /// Ajoute ou retire du temps (« +15 s », « −15 s »). Sur un repos
  /// terminé, repart de maintenant.
  RestTimer adjust(Duration delta, {required DateTime now}) {
    final raw = remaining(now) + delta;
    final left = raw.isNegative ? Duration.zero : raw;
    final total = duration + delta;
    final planned = total < left ? left : total;
    return isPaused
        ? RestTimer._(duration: planned, pausedLeft: left)
        : RestTimer._(duration: planned, endsAt: now.toUtc().add(left));
  }
}
