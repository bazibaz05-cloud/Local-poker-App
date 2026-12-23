import 'sound_kind.dart';

/// Sons de l'appli (fichiers WAV de `assets/sounds/`, générés par
/// `tool/generate_placeholder_sounds.dart`).
enum Sfx {
  /// Jeton posé (3 variantes tirées au hasard).
  chipPlace(['chip_place_1', 'chip_place_2', 'chip_place_3'], 300),

  /// Mises ramassées vers le pot.
  chipsStack(['chips_stack'], 600),

  /// Carte distribuée.
  cardDeal(['card_deal'], 200),

  /// Carte retournée.
  cardFlip(['card_flip'], 300),

  /// Parole (toc sur la table).
  checkKnock(['check_knock'], 300),

  /// Se coucher.
  fold(['fold'], 400),

  /// Tapis.
  allIn(['all_in'], 800),

  /// Pot gagné.
  potWin(['pot_win'], 1200),

  /// Dernières secondes de mon minuteur.
  timerAlert(['timer_alert'], 200),

  /// Nouveau niveau de blinds.
  levelUp(['level_up'], 1000);

  const Sfx(this.files, this.maxDurationMs);

  /// Noms des fichiers (sans extension), une entrée par variante.
  final List<String> files;

  /// Durée maximale du son (PLAN §9.7), pour libérer le lecteur.
  final int maxDurationMs;

  /// Famille, pour les réglages.
  SoundKind get kind => this == timerAlert ? SoundKind.timer : SoundKind.table;

  /// Chemin de l'asset d'une variante, relatif à `assets/`.
  static String assetOf(String file) => 'sounds/$file.wav';
}
