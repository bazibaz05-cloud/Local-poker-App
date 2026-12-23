/// Lecture en cours.
abstract interface class BrowserSound {
  /// Change le volume (0 à 1).
  set volume(double value);

  /// Arrête la lecture.
  void stop();
}

/// Moteur audio du navigateur (indisponible ici).
final class BrowserAudio {
  BrowserAudio._();

  /// Moteur partagé.
  static final BrowserAudio instance = BrowserAudio._();

  /// Charge un fichier de `assets/`.
  Future<void> load(String asset) => throw UnsupportedError('navigateur');

  /// Joue un fichier de `assets/`.
  Future<BrowserSound?> play(
    String asset, {
    required double volume,
    bool loop = false,
    double speed = 1,
  }) => throw UnsupportedError('navigateur');
}
