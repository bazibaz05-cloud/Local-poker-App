/// Synchronisation avec l'horloge de l'hôte, à partir des `PING`/`PONG`.
///
/// Chaque `PONG` donne un échantillon : aller-retour `rtt = t1 − t0` et
/// décalage `offset = hostTime − (t0 + t1) / 2`. On garde le décalage de
/// l'échantillon au plus petit aller-retour parmi les 8 derniers, ce qui
/// écarte les pics de latence.
final class ClockSync {
  /// Crée la synchronisation ; [window] échantillons sont conservés.
  ClockSync({this.window = 8});

  /// Nombre d'échantillons conservés.
  final int window;

  final List<({int rtt, int offset})> _samples = [];

  /// Ajoute l'échantillon d'un `PONG` : [t0] et [t1] sont les heures locales
  /// d'envoi et de réception, [hostTime] l'heure de l'hôte.
  void addSample({required int t0, required int t1, required int hostTime}) {
    if (t1 < t0) return;
    final rtt = t1 - t0;
    final offset = hostTime - ((t0 + t1) / 2).round();
    _samples.add((rtt: rtt, offset: offset));
    if (_samples.length > window) _samples.removeAt(0);
  }

  /// Oublie les échantillons (nouvel hôte ou nouvelle connexion).
  void reset() => _samples.clear();

  /// Vrai si au moins un échantillon est disponible.
  bool get hasEstimate => _samples.isNotEmpty;

  ({int rtt, int offset})? get _best {
    if (_samples.isEmpty) return null;
    return _samples.reduce((a, b) => b.rtt < a.rtt ? b : a);
  }

  /// Décalage estimé (heure de l'hôte − heure locale), 0 par défaut.
  int get offsetMs => _best?.offset ?? 0;

  /// Plus petit aller-retour observé.
  int? get bestRttMs => _best?.rtt;

  /// Heure de l'hôte correspondant à l'heure locale [localNow].
  int hostTimeAt(int localNow) => localNow + offsetMs;

  /// Temps restant avant l'échéance [hostDeadline], vu depuis [localNow]
  /// (jamais négatif). Purement cosmétique : seul l'hôte décide.
  int remainingMs(int hostDeadline, int localNow) {
    final left = hostDeadline - hostTimeAt(localNow);
    return left < 0 ? 0 : left;
  }
}
