/// Réglages de l'appli, persistés sur le téléphone.
///
/// Objet immuable : chaque modification crée une copie ([copyWith]).
final class AppSettings {
  /// Crée les réglages (valeurs par défaut).
  const AppSettings({
    this.soundOn = true,
    this.volume = 0.8,
    this.vibrationsOn = true,
    this.reducedMotion = false,
    this.allSoundsHere = false,
    this.lastPseudo = '',
    this.lastSsid = '',
    this.lastPassword = '',
    this.developerMode = false,
    this.demoBots = 5,
    this.fastBots = false,
  });

  /// Nombre minimal de bots de la démonstration.
  static const minDemoBots = 1;

  /// Nombre maximal de bots de la démonstration (table de 8).
  static const maxDemoBots = 7;

  /// Lit les réglages enregistrés (les valeurs absentes ou invalides
  /// reprennent leur valeur par défaut).
  factory AppSettings.fromJson(Map<String, Object?> json) {
    const d = AppSettings();
    T read<T>(String key, T fallback) {
      final value = json[key];
      return value is T ? value : fallback;
    }

    final volume = json['volume'];
    final demoBots = json['demoBots'];
    return AppSettings(
      soundOn: read('soundOn', d.soundOn),
      volume: volume is num ? volume.toDouble().clamp(0.0, 1.0) : d.volume,
      vibrationsOn: read('vibrationsOn', d.vibrationsOn),
      reducedMotion: read('reducedMotion', d.reducedMotion),
      allSoundsHere: read('allSoundsHere', d.allSoundsHere),
      lastPseudo: read('lastPseudo', d.lastPseudo),
      lastSsid: read('lastSsid', d.lastSsid),
      lastPassword: read('lastPassword', d.lastPassword),
      developerMode: read('developerMode', d.developerMode),
      demoBots: demoBots is int
          ? demoBots.clamp(minDemoBots, maxDemoBots)
          : d.demoBots,
      fastBots: read('fastBots', d.fastBots),
    );
  }

  /// Sons activés.
  final bool soundOn;

  /// Volume des sons (0 à 1).
  final double volume;

  /// Vibrations activées.
  final bool vibrationsOn;

  /// Animations réduites (durées nulles ou simples fondus).
  final bool reducedMotion;

  /// Tous les sons sur ce téléphone (sinon : sons répartis, décision D8).
  final bool allSoundsHere;

  /// Dernier pseudo utilisé.
  final String lastPseudo;

  /// Dernier nom de Wi-Fi saisi (hôte iOS).
  final String lastSsid;

  /// Dernier mot de passe Wi-Fi saisi (hôte iOS).
  final String lastPassword;

  /// Mode développeur : partie de démonstration et bots à la table.
  final bool developerMode;

  /// Nombre de bots de la partie de démonstration (1 à 7).
  final int demoBots;

  /// Bots rapides : ils répondent presque sans attendre.
  final bool fastBots;

  /// Copie modifiée.
  AppSettings copyWith({
    bool? soundOn,
    double? volume,
    bool? vibrationsOn,
    bool? reducedMotion,
    bool? allSoundsHere,
    String? lastPseudo,
    String? lastSsid,
    String? lastPassword,
    bool? developerMode,
    int? demoBots,
    bool? fastBots,
  }) => AppSettings(
    soundOn: soundOn ?? this.soundOn,
    volume: volume ?? this.volume,
    vibrationsOn: vibrationsOn ?? this.vibrationsOn,
    reducedMotion: reducedMotion ?? this.reducedMotion,
    allSoundsHere: allSoundsHere ?? this.allSoundsHere,
    lastPseudo: lastPseudo ?? this.lastPseudo,
    lastSsid: lastSsid ?? this.lastSsid,
    lastPassword: lastPassword ?? this.lastPassword,
    developerMode: developerMode ?? this.developerMode,
    demoBots: (demoBots ?? this.demoBots).clamp(minDemoBots, maxDemoBots),
    fastBots: fastBots ?? this.fastBots,
  );

  /// Représentation JSON.
  Map<String, Object?> toJson() => {
    'soundOn': soundOn,
    'volume': volume,
    'vibrationsOn': vibrationsOn,
    'reducedMotion': reducedMotion,
    'allSoundsHere': allSoundsHere,
    'lastPseudo': lastPseudo,
    'lastSsid': lastSsid,
    'lastPassword': lastPassword,
    'developerMode': developerMode,
    'demoBots': demoBots,
    'fastBots': fastBots,
  };

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.soundOn == soundOn &&
      other.volume == volume &&
      other.vibrationsOn == vibrationsOn &&
      other.reducedMotion == reducedMotion &&
      other.allSoundsHere == allSoundsHere &&
      other.lastPseudo == lastPseudo &&
      other.lastSsid == lastSsid &&
      other.lastPassword == lastPassword &&
      other.developerMode == developerMode &&
      other.demoBots == demoBots &&
      other.fastBots == fastBots;

  @override
  int get hashCode => Object.hash(
    soundOn,
    volume,
    vibrationsOn,
    reducedMotion,
    allSoundsHere,
    lastPseudo,
    lastSsid,
    lastPassword,
    developerMode,
    demoBots,
    fastBots,
  );
}
