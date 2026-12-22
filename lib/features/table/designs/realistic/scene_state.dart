import 'dart:math';

import 'package:poker_engine/poker_engine.dart';

import 'raster.dart';

/// Ambiance de la salle.
enum Mood {
  /// Soir d'hiver.
  winter(0x2B6A6A, 0x27436B, 0x6D7FA8, 0.52, 0x23264A),

  /// Après-midi.
  day(0x5B9A8B, 0x8FD0E0, 0xF8DFB4, 0.8, 0x4A4A62),

  /// Nuit.
  night(0x3C4A78, 0x161C40, 0x39407A, 0.36, 0x171734);

  const Mood(this.wall, this.skyTop, this.skyLow, this.ambient, this.tint);

  /// Couleur du mur.
  final int wall;

  /// Haut du ciel.
  final int skyTop;

  /// Bas du ciel.
  final int skyLow;

  /// Lumière loin du chandelier.
  final double ambient;

  /// Couleur de l'ombre.
  final int tint;
}

/// Créature qui emporte un joueur éliminé, avec les couleurs de son univers.
enum Creature {
  /// Soucoupe.
  saucer(0x2A2C66, 0x0B0D28, 0xB8FFCF),

  /// Ver des sables.
  worm(0xF6B36A, 0xB5622F, 0xFFE2A0),

  /// Kraken.
  kraken(0x2C86A8, 0x0C2348, 0x9FE0E8),

  /// Monstre-fleur.
  flower(0x8E1F35, 0x200A1E, 0xFF7A5C),

  /// T-Rex.
  rex(0x4F9A55, 0x133328, 0xD6F08A);

  const Creature(this.near, this.far, this.rim);

  /// Couleur proche.
  final int near;

  /// Couleur du fond.
  final int far;

  /// Couleur du bord de la faille.
  final int rim;
}

/// Réglages de la salle.
typedef RoomLook = ({int felt, int back, Mood mood, bool calm});

/// Couleurs du tapis : rouge, bleu, vert, prune.
const feltColors = [0xA5303C, 0x2B6A8C, 0x2F7A4D, 0x74407C];

/// Couleurs du dos des cartes : pétrole, corail, violet, encre.
const backColors = [0x1F6F78, 0xD9503F, 0x6A4AA0, 0x39404F];

/// Point de la scène.
typedef Spot = ({int x, int y});

/// Rectangle de la scène.
typedef Box = ({int x, int y, int w, int h});

/// Place d'un joueur : 0 pour moi, puis mes adversaires de gauche à droite.
final class Chair {
  /// Crée la place.
  const Chair({
    required this.x,
    required this.y,
    required this.side,
    required this.scale,
    required this.outer,
    required this.cards,
    required this.stack,
    required this.bet,
    required this.plate,
  });

  /// Milieu du buste.
  final int x;

  /// Bord de la table devant lui.
  final int y;

  /// Vers le centre : 1 à gauche de la table, -1 à droite.
  final int side;

  /// Taille du personnage.
  final double scale;

  /// Place du bout de la table.
  final bool outer;

  /// Ses cartes.
  final Spot cards;

  /// Son tapis.
  final Spot stack;

  /// Sa mise.
  final Spot bet;

  /// Décalage de son étiquette, pour ne pas toucher ses voisines.
  final int plate;
}

/// Placement de toute la scène pour une taille et un nombre d'adversaires.
final class RoomPlan {
  /// Calcule le placement.
  factory RoomPlan(int width, int height, int opponents) {
    final portrait = height > width;
    final w = width;
    final h = height;
    final cx = w / 2;
    final rx = w * 0.56;
    final top = px(h * (portrait ? 0.37 : 0.43));
    final ry = h * (portrait ? 0.52 : 0.68);
    double edge(num x) => top + ry * (1 - sqrt(1 - pow((x - cx) / rx, 2)));
    final by = px(h * (portrait ? 0.61 : 0.6));
    final hero = (x: px(cx), y: h - (portrait ? 16 : 6));
    final potY = by - 13;
    final many = opponents > 4;
    final fractions = (portrait ? _portrait : _landscape)[opponents] ?? [0.5];
    final chairs = [
      Chair(
        x: px(cx),
        y: hero.y,
        side: -1,
        scale: 1,
        outer: false,
        cards: (x: px(cx), y: hero.y - 20),
        stack: portrait
            ? (x: px(w * 0.17), y: h - 52)
            : (x: px(cx - 112), y: h - 14),
        bet: portrait
            ? (x: px(cx - 22), y: by + 53)
            : (x: px(cx - 66), y: h - 40),
        plate: 0,
      ),
      for (final (i, f) in fractions.indexed)
        _chair(
          x: px(w * f),
          y: px(edge(w * f)),
          side: f < 0.5 ? 1 : -1,
          scale: !portrait
              ? 1
              : const [1.05, 1.05, 1.0, 1.0, 1.0, 0.9, 0.82, 0.74][min(
                  7,
                  opponents,
                )],
          outer: opponents > 2 && (i == 0 || i == fractions.length - 1),
          portrait: portrait,
          cx: cx,
          by: by,
          many: many,
          plate: portrait && many ? (i.isOdd ? 11 : 0) : 0,
        ),
    ];
    final window = portrait
        ? (x: px(w / 2 - 37), y: px(top * 0.13), w: 74, h: px(top * 0.5))
        : (x: px(w / 2 - 40), y: 8, w: 80, h: px(top - 26));
    final shelfW = px(w * 0.27);
    final shelfY = portrait ? px(top * 0.38) : 44;
    final shelfX = w - 4 - shelfW;
    return RoomPlan._(
      width: w,
      height: h,
      portrait: portrait,
      cx: cx,
      rx: rx,
      ry: ry,
      cy: top + ry,
      top: top,
      boardY: by,
      potY: potY,
      hero: hero,
      muck: (x: px(cx), y: potY),
      chairs: chairs,
      window: window,
      shelf: (x: shelfX, y: shelfY, w: shelfW, h: 3),
      slate: portrait
          ? (x: 4, y: 34, w: 52, h: 31)
          : (x: 8, y: 31, w: 66, h: 37),
      radio: (x: shelfX + 3, y: shelfY - 15, w: 24, h: 15),
      cuckoo: portrait
          ? (x: 21, y: 71, w: 18, h: 32)
          : (x: px(w * 0.235) - 9, y: 51, w: 18, h: 32),
      painting: portrait
          ? (x: w - 43, y: px(top * 0.46), w: 22, h: 26)
          : (x: px(w * 0.765) - 11, y: 53, w: 22, h: 26),
      cat: (
        x: window.x + window.w - 26,
        y: window.y + window.h - 9,
        w: 22,
        h: 13,
      ),
      ashtray: portrait
          ? (x: w - 34, y: h - 58, w: 27, h: 13)
          : (x: px(cx + 122), y: h - 24, w: 27, h: 13),
      glass: portrait
          ? (x: w - 30, y: h - 82, w: 15, h: 17)
          : (x: px(cx + 100), y: h - 32, w: 15, h: 17),
    );
  }

  const RoomPlan._({
    required this.width,
    required this.height,
    required this.portrait,
    required this.cx,
    required this.rx,
    required this.ry,
    required this.cy,
    required this.top,
    required this.boardY,
    required this.potY,
    required this.hero,
    required this.muck,
    required this.chairs,
    required this.window,
    required this.shelf,
    required this.slate,
    required this.radio,
    required this.cuckoo,
    required this.painting,
    required this.cat,
    required this.ashtray,
    required this.glass,
  });

  static const _portrait = {
    1: [0.5],
    2: [0.27, 0.73],
    3: [0.15, 0.5, 0.85],
    4: [0.14, 0.32, 0.68, 0.86],
    5: [0.12, 0.29, 0.5, 0.71, 0.88],
    6: [0.1, 0.245, 0.41, 0.59, 0.755, 0.9],
    7: [0.085, 0.215, 0.355, 0.5, 0.645, 0.785, 0.915],
  };

  static const _landscape = {
    1: [0.5],
    2: [0.32, 0.68],
    3: [0.14, 0.5, 0.86],
    4: [0.12, 0.345, 0.655, 0.88],
    5: [0.1, 0.3, 0.5, 0.7, 0.9],
    6: [0.09, 0.25, 0.415, 0.585, 0.75, 0.91],
    7: [0.075, 0.215, 0.36, 0.5, 0.64, 0.785, 0.925],
  };

  static Chair _chair({
    required int x,
    required int y,
    required int side,
    required double scale,
    required bool outer,
    required bool portrait,
    required double cx,
    required int by,
    required bool many,
    required int plate,
  }) {
    final center = (x - cx).abs() < 24;
    // Au milieu de la table, la mise resterait cachée par le pot.
    final betX = center ? x + side * 30 : x - side * 2;
    return Chair(
      x: x,
      y: y,
      side: side,
      scale: scale,
      outer: outer,
      cards: outer
          ? (x: x + side * (portrait ? 12 : 26), y: y + (portrait ? 24 : 20))
          : (x: x, y: y + 18),
      stack: outer
          ? (x: x + side * (portrait ? -2 : 4), y: y + (portrait ? 34 : 44))
          : (
              x: x - side * (portrait ? (many ? 4 : 21) : 28),
              y: y + (portrait ? 33 : 30),
            ),
      bet: outer
          ? (
              x: x + side * (portrait ? 24 : 54),
              y: portrait ? by + 52 : by + 34,
            )
          : portrait
          ? (x: betX, y: by - (many && !center ? 22 : 16))
          : (x: x + px((cx - x) * 0.25) + (center ? side * 62 : 0), y: by + 12),
      plate: plate,
    );
  }

  /// Taille en pixels de la scène.
  final int width;

  /// Hauteur en pixels de la scène.
  final int height;

  /// Plus haute que large.
  final bool portrait;

  /// Centre de la table.
  final double cx;

  /// Rayon horizontal.
  final double rx;

  /// Rayon vertical.
  final double ry;

  /// Hauteur du centre.
  final double cy;

  /// Haut de la table.
  final int top;

  /// Haut des cartes communes.
  final int boardY;

  /// Bas du pot.
  final int potY;

  /// Mes mains.
  final Spot hero;

  /// Cartes jetées.
  final Spot muck;

  /// Places : la mienne, puis les adversaires.
  final List<Chair> chairs;

  /// Fenêtre.
  final Box window;

  /// Étagère de droite.
  final Box shelf;

  /// Tableau noir.
  final Box slate;

  /// Radio.
  final Box radio;

  /// Coucou.
  final Box cuckoo;

  /// Tableau.
  final Box painting;

  /// Chat.
  final Box cat;

  /// Cendrier.
  final Box ashtray;

  /// Verre.
  final Box glass;

  /// Largeur d'une carte commune.
  int get cardW => portrait ? 25 : 26;

  /// Hauteur d'une carte commune.
  int get cardH => 34;

  /// Bas du mur, là où il bascule.
  int get wallBase => px(edge(4)) + 6;

  /// Bord de la table à l'abscisse [x].
  double edge(num x) =>
      top + ry * (1 - sqrt(max(0, 1 - pow((x - cx) / rx, 2))));
}

/// Pose et jetons d'un joueur.
final class Pose {
  /// Visage et habits (0 à 6), stable toute la partie.
  int look = 0;

  /// Nom écrit sur l'étiquette.
  String name = '';

  /// Tapis affiché.
  int stack = 0;

  /// Mise posée devant lui.
  int bet = 0;

  /// Nombre de cartes devant lui.
  int hole = 0;

  /// Ses cartes, si elles sont connues.
  List<Card> cards = const [];

  /// Avancement du dévoilement, `null` tant qu'elles sont cachées.
  double? show;

  /// Se couche (1 : couché).
  double fold = 0;

  /// Tend le bras.
  double arm = 0;

  /// Tapote la table.
  double tap = 0;

  /// Regarde ses cartes.
  double peek = 0;

  /// Déçu.
  bool sad = false;

  /// N'est plus à table.
  bool gone = false;

  /// Créature qui l'a emporté.
  Creature? relic;

  /// Absent ou déconnecté.
  bool away = false;
}

/// Bulle au-dessus d'un joueur.
typedef Bubble = ({
  int seat,
  String text,
  double from,
  double length,
  bool hot,
});

/// Bandeau au centre.
typedef Banner = ({String text, double from, double length, bool hot});

/// Départ ou arrivée d'un jeton en vol.
enum ChipPlace {
  /// Tapis d'un joueur.
  stack,

  /// Mise d'un joueur.
  bet,

  /// Pot.
  pot,

  /// Jetons que je tiens.
  held,
}

/// Jeton en vol pendant une image.
typedef FlyingChip = ({
  int value,
  (ChipPlace, int) from,
  int fromIndex,
  int fromCount,
  (ChipPlace, int) to,
  int toIndex,
  int toCount,
  double t,
  double lift,
});

/// Carte commune et avancement de sa distribution.
final class BoardCard {
  /// Crée la carte.
  BoardCard(this.card, this.t);

  /// Carte.
  final Card card;

  /// Avancement (0 : au paquet, 1 : retournée).
  double t;
}

/// Tout ce que la scène dessine à un instant.
final class SceneState {
  /// Crée une scène pour [players] places.
  SceneState(int players) : poses = List.generate(players, (_) => Pose());

  /// Joueurs : moi, puis mes adversaires de gauche à droite.
  final List<Pose> poses;

  /// Je joue (sinon, spectateur).
  bool seated = true;

  /// Pot affiché.
  int pot = 0;

  /// Cartes communes.
  final List<BoardCard> board = [];

  /// Jetons en vol.
  final List<FlyingChip> flying = [];

  /// Cartes distribuées en vol : place, rang, avancement.
  final List<({int seat, int index, double t})> dealt = [];

  /// Bulles.
  final List<Bubble> bubbles = [];

  /// Bandeau.
  Banner? banner;

  /// Joueur qui parle, ou -1.
  int turn = -1;

  /// Part du temps restante de celui qui parle.
  double turnLeft = 0;

  /// Donneur, ou -1.
  int dealer = -1;

  /// Petite et grosse blind, ou -1.
  int small = -1;

  /// Grosse blind, ou -1.
  int big = -1;

  /// Cartes gagnantes.
  Set<Card> winning = const {};

  /// Mise en avant des cartes gagnantes (0 à 1).
  double glow = 0;

  /// Secousse.
  double shake = 0;

  /// Je lève mes cartes (0 à 1).
  double hold = 0;

  /// Montant choisi au curseur.
  int selected = 0;

  /// Soulèvement de chaque jeton de mon tapis.
  List<double> lifts = [];

  /// Main gauche posée sur les jetons.
  double grab = 0;

  /// Part du temps restant pour montrer mes cartes (0 : pas de choix).
  double showTimer = 0;

  /// Niveau de blinds et part écoulée.
  double burn = 0;

  /// Texte du temps restant au niveau.
  String levelLeft = '';

  /// Élimination en cours.
  ({int seat, Creature creature, double t})? abduction;

  /// Historique de mon tapis, pour le tableau noir.
  List<int> history = const [];

  /// Tapis de départ.
  int startingStack = 0;
}
