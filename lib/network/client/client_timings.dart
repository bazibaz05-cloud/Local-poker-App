/// Enchaînement des tentatives de reconnexion : 0,5, 1, 2, 3 puis 5 s,
/// pendant 2 minutes au plus.
final class ReconnectPolicy {
  /// Crée la politique.
  const ReconnectPolicy({
    this.delays = const [
      Duration(milliseconds: 500),
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 3),
      Duration(seconds: 5),
    ],
    this.window = const Duration(minutes: 2),
  });

  /// Délais successifs (le dernier se répète).
  final List<Duration> delays;

  /// Durée maximale des tentatives.
  final Duration window;

  /// Délai avant la tentative [attempt] (0 pour la première), sachant que
  /// [elapsed] s'est écoulé depuis la perte de connexion ; `null` si la
  /// fenêtre est dépassée et qu'il faut abandonner.
  Duration? delayBefore(int attempt, Duration elapsed) {
    if (elapsed >= window) return null;
    final delay = delays[attempt.clamp(0, delays.length - 1)];
    return elapsed + delay > window ? window - elapsed : delay;
  }

  /// Politique dont tous les délais sont multipliés par [factor].
  ReconnectPolicy scaled(double factor) => ReconnectPolicy(
    delays: [for (final d in delays) _scale(d, factor)],
    window: _scale(window, factor),
  );
}

/// Délais du client.
final class ClientTimings {
  /// Délais par défaut (ceux de la vraie partie).
  const ClientTimings({
    this.pingInterval = const Duration(seconds: 3),
    this.silenceTimeout = const Duration(seconds: 10),
    this.watchdogInterval = const Duration(seconds: 1),
    this.connectTimeout = const Duration(seconds: 5),
    this.handshakeTimeout = const Duration(seconds: 5),
    this.reconnect = const ReconnectPolicy(),
  });

  /// Tous les délais multipliés par [factor] (simulation accélérée).
  factory ClientTimings.scaled(double factor) {
    const base = ClientTimings();
    return ClientTimings(
      pingInterval: _scale(base.pingInterval, factor),
      silenceTimeout: _scale(base.silenceTimeout, factor),
      watchdogInterval: _scale(base.watchdogInterval, factor),
      // L'ouverture d'un socket ne s'accélère pas : on garde de la marge.
      connectTimeout: base.connectTimeout,
      handshakeTimeout: base.handshakeTimeout,
      reconnect: base.reconnect.scaled(factor),
    );
  }

  /// Période des `PING`.
  final Duration pingInterval;

  /// Silence de l'hôte au-delà duquel la connexion est considérée perdue.
  final Duration silenceTimeout;

  /// Période de vérification du silence.
  final Duration watchdogInterval;

  /// Délai maximal d'ouverture du WebSocket.
  final Duration connectTimeout;

  /// Délai maximal entre l'ouverture et `JOIN_ACK`.
  final Duration handshakeTimeout;

  /// Politique de reconnexion.
  final ReconnectPolicy reconnect;
}

Duration _scale(Duration d, double factor) =>
    Duration(microseconds: (d.inMicroseconds * factor).round());
