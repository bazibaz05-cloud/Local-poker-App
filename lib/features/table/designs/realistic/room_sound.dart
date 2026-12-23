import 'dart:math';

import '../../../../app/sound/sound_kind.dart';
import 'scene_state.dart';

/// Bruits de la salle, joués seulement sur ce téléphone. Ceux de la table
/// (jetons, cartes, check) passent par les sons communs à tous les designs.
enum RoomSound {
  /// Jeton soulevé au curseur ou roulé entre les doigts.
  chip(0.3),

  /// Mes cartes se lèvent.
  lift(0.45),

  /// Mes cartes se reposent.
  drop(0.45),

  /// Caisse enregistreuse.
  cash(0.3),

  /// Fenêtre ouverte.
  wind(0.7),

  /// Chat.
  cat(0.7),

  /// Coucou.
  cuckoo(0.7),

  /// Bouteille cassée.
  glass(0.7),

  /// Gorgées de whisky.
  gulp(1),

  /// Délire du premier verre.
  delirium(1),

  /// Tête qui tourne.
  dizzy(1),

  /// Rot.
  burp(1),

  /// Briquet et braise.
  lighter(1),

  /// Fumée soufflée.
  exhale(1),

  /// Bouton de la radio, tableau.
  click(0.7),

  /// Applaudissement.
  clap(0.05),

  /// Doigt qui tambourine.
  tap(0.05),

  /// Poing sur la table.
  thump(0.6),

  /// Chandelier poussé.
  chandelier(0.7);

  const RoomSound(this.dose);

  /// Vitesse à laquelle ce bruit s'efface quand on le répète.
  final double dose;

  /// Famille, pour les réglages.
  SoundKind get kind => switch (this) {
    chip || lift || drop || cash => SoundKind.table,
    wind || cat || cuckoo || glass || click || chandelier => SoundKind.room,
    gulp ||
    delirium ||
    dizzy ||
    burp ||
    lighter ||
    exhale ||
    clap ||
    tap ||
    thump => SoundKind.gestures,
  };

  /// Fichier.
  String get file => 'saloon/$name.wav';
}

/// Musiques de la salle.
enum RoomMusic {
  /// Radio : vieil air folklorique russe.
  russian('VIEUX PUZZLE RUSSE', loop: true),

  /// Radio : composition originale.
  lounge('SALON PIXEL', loop: true),

  /// Soucoupe, composition originale.
  saucer(''),

  /// Ver des sables, composition originale.
  worm(''),

  /// Kraken, composition originale.
  kraken(''),

  /// Monstre-fleur, composition originale.
  flower(''),

  /// Dinosaure, composition originale.
  rex(''),

  /// Strauss, Ainsi parlait Zarathoustra.
  saucerClassic(''),

  /// Holst, Mars.
  wormClassic(''),

  /// Chant de marins traditionnel.
  krakenClassic(''),

  /// Grieg, Dans l'antre du roi de la montagne.
  rexClassic('');

  const RoomMusic(this.title, {this.loop = false});

  /// Titre annoncé.
  final String title;

  /// Tourne en boucle.
  final bool loop;

  /// Fichier.
  String get file => 'saloon/$name.mp3';

  /// Famille, pour les réglages.
  SoundKind get kind =>
      stations.contains(this) ? SoundKind.radio : SoundKind.creatures;

  /// Stations de radio, dans l'ordre.
  static const stations = [russian, lounge];

  /// Musique de [creature] ; [choice] : style des sagas, airs classiques,
  /// aucune.
  static RoomMusic? of(Creature creature, int choice) => switch (creature) {
    _ when choice == 2 => null,
    Creature.saucer => choice == 1 ? saucerClassic : saucer,
    Creature.worm => choice == 1 ? wormClassic : worm,
    Creature.kraken => choice == 1 ? krakenClassic : kraken,
    Creature.flower => flower,
    Creature.rex => choice == 1 ? rexClassic : rex,
  };
}

/// Atténue un bruit répété trop vite : il s'efface, puis se tait, et
/// retrouve son volume après une pause.
final class SoundDamper {
  final Map<RoomSound, ({double load, double at})> _loads = {};

  /// Volume (0 à 1) de [sound] joué à l'instant [now], en secondes.
  double volumeOf(RoomSound sound, double now) {
    final last = _loads[sound] ?? (load: 0, at: now);
    final load = last.load * exp(-(now - last.at) / 1.3) + 1;
    _loads[sound] = (load: load, at: now);
    final v = 1 / (1 + sound.dose * pow(max(0, load - 1.2), 1.35));
    return v < 0.09 ? 0 : v;
  }
}

/// Lecteur des sons de la salle.
abstract interface class RoomAudio {
  /// Joue un bruit.
  void play(RoomSound sound, {double volume = 1});

  /// Change la musique (`null` : silence) ; [speed] : vitesse de lecture.
  void music(RoomMusic? music, {double speed = 1});
}
