/// Délais de l'hôte : réseau, tolérance et rythme de la partie.
///
/// Les minuteurs réglés par l'utilisateur (action, banque de temps, niveaux)
/// viennent de la configuration de la table ; [timeScale] permet de les
/// accélérer en simulation (par exemple 0,01 : 30 s deviennent 300 ms).
final class HostTimings {
  /// Délais par défaut (ceux de la vraie partie).
  const HostTimings({
    this.timeScale = 1,
    this.heartbeatTimeout = const Duration(seconds: 10),
    this.sweepInterval = const Duration(seconds: 1),
    this.handshakeTimeout = const Duration(seconds: 10),
    this.actionGrace = const Duration(milliseconds: 500),
    this.gameStartDelay = const Duration(seconds: 2),
    this.streetDelay = const Duration(milliseconds: 800),
    this.runoutStreetDelay = const Duration(milliseconds: 1500),
    this.betweenHands = const Duration(seconds: 4),
    this.perSidePot = const Duration(seconds: 1),
    this.showChoice = const Duration(seconds: 2),
    this.gestureGap = const Duration(milliseconds: 1200),
    this.elimination = const Duration(seconds: 2),
    this.absentActionDelay = const Duration(seconds: 1),
  });

  /// Tous les délais multipliés par [factor] (simulation accélérée). Les
  /// délais réseau (silence, poignée de main) utilisent [networkFactor] s'il
  /// est donné, pour éviter de fausses déconnexions sous forte charge.
  factory HostTimings.scaled(double factor, {double? networkFactor}) {
    Duration s(Duration d) =>
        Duration(microseconds: (d.inMicroseconds * factor).round());
    final net = networkFactor ?? factor;
    Duration n(Duration d) =>
        Duration(microseconds: (d.inMicroseconds * net).round());
    const base = HostTimings();
    return HostTimings(
      timeScale: factor,
      heartbeatTimeout: n(base.heartbeatTimeout),
      sweepInterval: n(base.sweepInterval),
      handshakeTimeout: n(base.handshakeTimeout),
      actionGrace: s(base.actionGrace),
      gameStartDelay: s(base.gameStartDelay),
      streetDelay: s(base.streetDelay),
      runoutStreetDelay: s(base.runoutStreetDelay),
      betweenHands: s(base.betweenHands),
      perSidePot: s(base.perSidePot),
      showChoice: s(base.showChoice),
      gestureGap: s(base.gestureGap),
      elimination: s(base.elimination),
      absentActionDelay: s(base.absentActionDelay),
    );
  }

  /// Facteur appliqué aux minuteurs de la configuration.
  final double timeScale;

  /// Silence au-delà duquel un joueur est déclaré déconnecté.
  final Duration heartbeatTimeout;

  /// Période de vérification des silences.
  final Duration sweepInterval;

  /// Délai maximal pour terminer la poignée de main.
  final Duration handshakeTimeout;

  /// Tolérance invisible après l'échéance d'une action (latence).
  final Duration actionGrace;

  /// Pause entre le lancement et la première main.
  final Duration gameStartDelay;

  /// Pause entre la fin d'un tour d'enchères et les cartes suivantes.
  final Duration streetDelay;

  /// Pause entre deux tours quand les joueurs sont à tapis.
  final Duration runoutStreetDelay;

  /// Pause entre deux mains.
  final Duration betweenHands;

  /// Pause supplémentaire par pot secondaire.
  final Duration perSidePot;

  /// Pause supplémentaire quand un joueur peut choisir de montrer ses cartes.
  final Duration showChoice;

  /// Temps minimal entre deux gestes d'un même joueur.
  final Duration gestureGap;

  /// Pause supplémentaire quand un joueur est éliminé.
  final Duration elimination;

  /// Délai de l'action automatique d'un joueur absent.
  final Duration absentActionDelay;

  /// Durée de la configuration, mise à l'échelle.
  Duration scale(Duration configured) =>
      Duration(microseconds: (configured.inMicroseconds * timeScale).round());
}
