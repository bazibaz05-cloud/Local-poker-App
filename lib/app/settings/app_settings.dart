import '../../network/protocol/player_style.dart';
import '../sound/sound_kind.dart';
import 'table_design.dart';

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
    this.muteWithRinger = false,
    this.lastPseudo = '',
    this.lastSsid = '',
    this.lastPassword = '',
    this.design = TableDesign.classique,
    this.designChoices = const DesignChoices(),
    this.mutedSounds = const {},
    this.style,
  });

  /// Lit les réglages enregistrés (les valeurs absentes ou invalides
  /// reprennent leur valeur par défaut).
  factory AppSettings.fromJson(Map<String, Object?> json) {
    const d = AppSettings();
    T read<T>(String key, T fallback) {
      final value = json[key];
      return value is T ? value : fallback;
    }

    final volume = json['volume'];
    return AppSettings(
      soundOn: read('soundOn', d.soundOn),
      volume: volume is num ? volume.toDouble().clamp(0.0, 1.0) : d.volume,
      vibrationsOn: read('vibrationsOn', d.vibrationsOn),
      reducedMotion: read('reducedMotion', d.reducedMotion),
      allSoundsHere: read('allSoundsHere', d.allSoundsHere),
      muteWithRinger: read('muteWithRinger', d.muteWithRinger),
      lastPseudo: read('lastPseudo', d.lastPseudo),
      lastSsid: read('lastSsid', d.lastSsid),
      lastPassword: read('lastPassword', d.lastPassword),
      design: TableDesign.values.firstWhere(
        (v) => v.name == json['design'],
        orElse: () => d.design,
      ),
      designChoices: DesignChoices.fromJson(json['designChoices']),
      mutedSounds: {
        if (json['mutedSounds'] case final List<Object?> names)
          for (final kind in SoundKind.values)
            if (names.contains(kind.name)) kind,
      },
      style: switch (json['style']) {
        final Map<String, Object?> style => PlayerStyle.fromJson(style),
        _ => null,
      },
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

  /// Se taire quand le téléphone est en silencieux ou en vibreur (Android).
  final bool muteWithRinger;

  /// Dernier pseudo utilisé.
  final String lastPseudo;

  /// Dernier nom de Wi-Fi saisi (hôte iOS).
  final String lastSsid;

  /// Dernier mot de passe Wi-Fi saisi (hôte iOS).
  final String lastPassword;

  /// Design de la table sur ce téléphone.
  final TableDesign design;

  /// Réglages propres aux designs (couleurs, tapis…).
  final DesignChoices designChoices;

  /// Familles de sons coupées.
  final Set<SoundKind> mutedSounds;

  /// Mon personnage, mes cartes et mes jetons ; `null` tant que je n'ai rien
  /// choisi.
  final PlayerStyle? style;

  /// Copie modifiée.
  AppSettings copyWith({
    bool? soundOn,
    double? volume,
    bool? vibrationsOn,
    bool? reducedMotion,
    bool? allSoundsHere,
    bool? muteWithRinger,
    String? lastPseudo,
    String? lastSsid,
    String? lastPassword,
    TableDesign? design,
    DesignChoices? designChoices,
    Set<SoundKind>? mutedSounds,
    PlayerStyle? Function()? style,
  }) => AppSettings(
    soundOn: soundOn ?? this.soundOn,
    volume: volume ?? this.volume,
    vibrationsOn: vibrationsOn ?? this.vibrationsOn,
    reducedMotion: reducedMotion ?? this.reducedMotion,
    allSoundsHere: allSoundsHere ?? this.allSoundsHere,
    muteWithRinger: muteWithRinger ?? this.muteWithRinger,
    lastPseudo: lastPseudo ?? this.lastPseudo,
    lastSsid: lastSsid ?? this.lastSsid,
    lastPassword: lastPassword ?? this.lastPassword,
    design: design ?? this.design,
    designChoices: designChoices ?? this.designChoices,
    mutedSounds: mutedSounds ?? this.mutedSounds,
    style: style == null ? this.style : style(),
  );

  /// Représentation JSON.
  Map<String, Object?> toJson() => {
    'soundOn': soundOn,
    'volume': volume,
    'vibrationsOn': vibrationsOn,
    'reducedMotion': reducedMotion,
    'allSoundsHere': allSoundsHere,
    'muteWithRinger': muteWithRinger,
    'lastPseudo': lastPseudo,
    'lastSsid': lastSsid,
    'lastPassword': lastPassword,
    'design': design.name,
    'designChoices': designChoices.toJson(),
    'mutedSounds': [for (final kind in mutedSounds) kind.name],
    'style': ?style?.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.soundOn == soundOn &&
      other.volume == volume &&
      other.vibrationsOn == vibrationsOn &&
      other.reducedMotion == reducedMotion &&
      other.allSoundsHere == allSoundsHere &&
      other.muteWithRinger == muteWithRinger &&
      other.lastPseudo == lastPseudo &&
      other.lastSsid == lastSsid &&
      other.lastPassword == lastPassword &&
      other.design == design &&
      other.designChoices == designChoices &&
      other.mutedSounds.length == mutedSounds.length &&
      other.mutedSounds.containsAll(mutedSounds) &&
      other.style == style;

  @override
  int get hashCode => Object.hash(
    soundOn,
    volume,
    vibrationsOn,
    reducedMotion,
    allSoundsHere,
    muteWithRinger,
    lastPseudo,
    lastSsid,
    lastPassword,
    design,
    designChoices,
    Object.hashAllUnordered(mutedSounds),
    style,
  );
}
