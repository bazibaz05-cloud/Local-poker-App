import 'dart:math';

import 'raster.dart';
import 'scene_state.dart';

/// Ce qui change l'attitude des joueurs à un instant.
typedef PeopleMood = ({
  double now,
  bool calm,

  /// La radio joue : ils dodelinent.
  bool music,

  /// Le whisky leur donne des yeux ronds.
  double dizzy,
});

/// Traits d'un personnage : silhouette (1 à 4), peau, cheveux, habit.
typedef _Person = ({int kind, int skin, int hair, int top});

const List<_Person> _people = [
  (kind: 1, skin: 0xC98A5E, hair: 0x33233A, top: 0xD99A3C),
  (kind: 2, skin: 0xEEBD97, hair: 0xD9D4CC, top: 0x5A6F8C),
  (kind: 3, skin: 0xF2C5A2, hair: 0xD8526B, top: 0x3E4456),
  (kind: 4, skin: 0x8D5A3F, hair: 0x241C26, top: 0x4F8A6A),
  (kind: 3, skin: 0xA56A48, hair: 0x3F8F9A, top: 0x7A4460),
  (kind: 1, skin: 0xF0C3A0, hair: 0xB5652F, top: 0x4A7A8C),
  (kind: 2, skin: 0x9A6444, hair: 0x3A3038, top: 0x8A4038),
];

/// Nombre de personnages différents.
int get peopleCount => _people.length;

/// Couleurs d'un personnage, ternies quand il est couché.
final class _Palette {
  _Palette(this.who, this.fold);

  final _Person who;
  final double fold;

  int call(int c) => fold > 0 ? blend(c, 0x1D2440, 0.42 * fold) : c;

  late final int skin = this(who.skin);
  late final int skinShade = this(blend(who.skin, 0x7A2F45, 0.38));
  late final int hair = this(who.hair);
  late final int hairShade = this(darker(who.hair, 0.35));
  late final int hairLight = this(lighter(who.hair, 0.3));
  late final int top = this(who.top);
  late final int topShade = this(darker(who.top, 0.35));
  late final int topLight = this(lighter(who.top));
}

/// Dessine le joueur de la place [i], derrière la table.
void drawPerson(Raster g, RoomPlan plan, SceneState s, int i, PeopleMood mood) {
  final pose = s.poses[i];
  final chair = plan.chairs[i];
  final who = _people[pose.look % _people.length];
  final c = _Palette(who, pose.fold);
  final k = chair.scale;
  final side = chair.side;
  final now = mood.now;
  final calm = mood.calm;
  final acting = s.turn == i;
  final breath = calm ? 0.0 : sin(now * 1.7 + i * 2) * 0.8;
  final lean = pose.arm * 3 - pose.fold * 3;
  final x = chair.x + px(lean * side * 0.4);
  final y =
      chair.y +
      (mood.music && !calm ? px(sin(now * 8 + i).abs() * -1.6) : 0) +
      px(breath * 0.6) +
      px(pose.fold * 3 - pose.arm * 2);
  void oval(num dx, num dy, num rx, num ry, int color) =>
      g.oval(x + dx * k, y + dy * k, rx * k, ry * k, color);
  void rect(num dx, num dy, num w, num h, int color) =>
      g.rect(x + dx * k, y + dy * k, max(1, w * k), max(1, h * k), color);
  void poly(List<num> points, int color) => g.poly([
    for (final (n, v) in points.indexed) (n.isEven ? x : y) + v * k,
  ], color);
  final hy = -39 + pose.peek * 4 + (acting && !calm ? sin(now * 3) * 0.5 : 0);
  final kind = who.kind;

  // Cheveux de derrière.
  if (kind == 1) {
    oval(0, hy + 4, 17, 18, c.hairShade);
    oval(-11, hy + 15, 8, 12, c.hairShade);
    oval(11, hy + 15, 8, 12, c.hairShade);
    for (final (u, v) in const [
      (-15, 2), (15, 2), (-16, 12), (16, 12), (-14, 22), (14, 22), //
    ]) {
      oval(u, hy + v, 5, 5, c.hair);
    }
  }
  if (kind == 3) oval(0, hy - 1, 14.5, 15, c.hairShade);

  // Buste.
  oval(0, 0, 25, 24, c.topShade);
  oval(side * 2, 1, 22, 23, c.top);
  oval(side * 9, -13, 9, 6, c.topLight);
  oval(side * 8, -11, 9, 6, c.top);
  rect(-5, -28, 10, 10, c.skinShade);
  switch (kind) {
    case 1:
      oval(0, -18, 9, 5, c.skin);
      rect(-7, -14, 14, 1, c.topShade);
    case 2:
      poly([-9, -23, 0, -10, 9, -23], c(0xF3E6CB));
      rect(-1.5, -19, 3, 18, c(0xB5443F));
      poly([-10, -24, -2, -4, -14, -6], c.topShade);
      poly([10, -24, 2, -4, 14, -6], c.topShade);
    case 3:
      oval(0, -22, 12, 6, c.topShade);
      oval(0, -23, 9, 4, c(0x262A3A));
      rect(-6, -18, 1, 9, c(Ink.paper));
      rect(5, -18, 1, 9, c(Ink.paper));
    default:
      rect(-7, -24, 14, 5, c.topLight);
      rect(-7, -20, 14, 1, c.topShade);
      for (var n = -16; n < 16; n += 4) {
        rect(n, -8, 2, 2, c.topLight);
      }
      for (var n = -18; n < 18; n += 4) {
        rect(n, -3, 2, 2, c.topShade);
      }
  }

  // Tête.
  oval(-12, hy + 1, 2.5, 4, c.skinShade);
  oval(12, hy + 1, 2.5, 4, c.skinShade);
  oval(0, hy, 12, 14, c.skinShade);
  oval(side * 1.4, hy - 0.5, 10.4, 13, c.skin);

  // Expression.
  final fx = s.abduction;
  final victim = fx != null && fx.seat == i && fx.t > 0.2;
  final down = pose.peek > 0.3 ? 2 : 0;
  final asleep = pose.away && !victim;
  final blink = asleep || !calm && !victim && (now * 0.9 + i * 1.37) % 4 < 0.13;
  int toward(int seat) => (plan.chairs[seat].x - chair.x).sign;
  final gaze = fx != null
      ? toward(fx.seat)
      : pose.peek > 0.3 || s.hold > 0.4 || s.turn <= 0
      ? 0
      : s.turn == i
      ? side
      : toward(s.turn);
  final eye = c(0x2A2034);
  final white = c(0xFFF6E6);
  final ending = s.glow > 0;
  for (final e in const [-5, 5]) {
    if (blink) {
      rect(e - 2, hy + 1, 4, 1, eye);
      continue;
    }
    rect(e - 2, hy - 1, 4, 4, white);
    if (victim) {
      rect(e - 2, hy - 3, 4, 6, white);
      rect(e - 1, hy - 1, 2, 2, eye);
    } else if (mood.dizzy > 0.2 && !calm) {
      rect(e - 3, hy - 3, 6, 6, white);
      rect(
        e - 1 + cos(now * 7 + e) * 2,
        hy - 1 + sin(now * 7 + e) * 2,
        2,
        2,
        eye,
      );
    } else {
      rect(e - 1 + gaze, hy - 1 + down, 2, 4 - down, eye);
      if (down == 0) rect(e - 1 + gaze, hy - 1, 1, 1, white);
    }
    rect(e - 2, hy - 2, 4, 1, c.skinShade);
  }
  rect(side > 0 ? -1 : 0, hy + 1, 1, 4, c.skinShade);
  rect(-1, hy + 5, 3, 1, c.skinShade);
  final sad = ending && pose.sad;
  for (final e in const [-5, 5]) {
    rect(
      e - 2.5,
      hy - 5 + (acting ? -1 : 0) + (sad ? -1 : 0),
      5,
      kind == 2 ? 2 : 1,
      kind == 2 ? c.hair : c.hairShade,
    );
  }
  if (victim) {
    oval(0, hy + 9, 3.4, 3.6, eye);
  } else if (sad) {
    rect(-3, hy + 9, 6, 1, eye);
    rect(-4, hy + 10, 1, 1, eye);
    rect(3, hy + 10, 1, 1, eye);
  } else if (ending && pose.fold == 0 || acting) {
    rect(-3, hy + 9, 6, 1, eye);
  } else {
    rect(-3, hy + 8, 6, 1, c(0x8E3C44));
    rect(3, hy + 7, 1, 1, c(0x8E3C44));
  }

  // Signes distinctifs.
  switch (kind) {
    case 1:
      oval(0, hy - 11, 13, 6, c.hair);
      oval(-10, hy - 7, 5, 6, c.hair);
      oval(10, hy - 7, 5, 6, c.hair);
      oval(side * 4, hy - 13, 6, 2, c.hairLight);
      oval(-13, hy + 8, 2, 2, c(0xF2C14E));
      oval(13, hy + 8, 2, 2, c(0xF2C14E));
      rect(-2, hy + 8, 4, 1, c(0xA8323E));
    case 2:
      oval(-4, hy + 7, 5, 2.4, c.hair);
      oval(4, hy + 7, 5, 2.4, c.hair);
      oval(-11, hy + 1, 2, 5, c.hair);
      oval(11, hy + 1, 2, 5, c.hair);
      final cap = c(0x7A5A44);
      final shade = c(0x553B32);
      oval(0, hy - 10, 15, 7, shade);
      oval(side, hy - 11, 14, 6.5, cap);
      for (var n = -10; n < 12; n += 5) {
        rect(n, hy - 16 + n.abs() * 0.2, 1, 9 - n.abs() * 0.2, shade);
      }
      rect(-12, hy - 7, 24, 3, shade);
      rect(-9, hy - 5, 18, 2, c(0x3B2A2A));
    case 3:
      oval(-3, hy - 11, 12, 6, c.hair);
      poly([
        -13, hy - 10, 13, hy - 12, 11, hy - 3, 4, hy - 8, -8, hy - 2, //
        -13, hy + 3,
      ], c.hair);
      rect(-6, hy - 14, 9, 1, c.hairLight);
      rect(-4, hy - 12, 5, 1, c.hairLight);
      // Casque audio.
      final shell = c(0xF3E6CB);
      final pad = c(0x3F8F9A);
      for (var n = -14; n <= 14; n++) {
        rect(n, hy - sqrt(1 - pow(n / 14.6, 2)) * 17, 1.4, 2.5, shell);
      }
      oval(-14, hy + 1, 4, 6, shell);
      oval(14, hy + 1, 4, 6, shell);
      oval(-14.5, hy + 1, 2, 4, pad);
      oval(14.5, hy + 1, 2, 4, pad);
      rect(-8, hy + 4, 1, 1, c.skinShade);
      rect(7, hy + 4, 1, 1, c.skinShade);
    default:
      oval(0, hy - 11, 11.5, 5, c.hair);
      rect(-11, hy - 10, 2, 9, c.hair);
      rect(10, hy - 10, 2, 9, c.hair);
      rect(-5, hy - 14, 8, 1, c.hairLight);
      poly([
        -12, hy + 1, -8, hy + 5, 8, hy + 5, 12, hy + 1, 9, hy + 13, //
        0, hy + 17, -9, hy + 13,
      ], c.hair);
      rect(-4, hy + 8, 8, 2, c(0xA85548));
      final gold = c(0xF2C14E);
      for (final e in const [-6, 5]) {
        rect(e - 3, hy - 3, 7, 1, gold);
        rect(e - 3, hy + 4, 7, 1, gold);
        rect(e - 4, hy - 2, 1, 6, gold);
        rect(e + 4, hy - 2, 1, 6, gold);
      }
      rect(-1, hy - 1, 1, 1, gold);
  }
}

/// Bras et mains du joueur [i], posés sur la table.
void drawArms(Raster g, RoomPlan plan, SceneState s, int i) {
  final pose = s.poses[i];
  if (pose.peek > 0.3) return;
  final chair = plan.chairs[i];
  final c = _Palette(_people[pose.look % _people.length], pose.fold);
  final k = chair.scale;
  final target = pose.fold > 0 && pose.fold < 1 ? chair.cards : chair.bet;
  final knock = pose.tap > 0 ? -sin(pose.tap * pi * 2).abs() * 5 : 0.0;
  for (final e in const [-1, 1]) {
    var hx = chair.x + e * 20 * k;
    var hy = chair.y + 9.0;
    final used = e == chair.side;
    if (used) {
      hx = mixNum(hx, target.x - chair.side * 4, pose.arm * 0.72);
      hy = mixNum(hy, target.y - 6, pose.arm * 0.72) + knock;
    }
    final sx = chair.x + e * 21 * k;
    final sy = chair.y + 1;
    g
      ..limb(
        sx,
        sy,
        mixNum(sx, hx, 0.8),
        mixNum(sy, hy, 0.8) - 1,
        5 * k,
        4 * k,
        c.topShade,
      )
      ..limb(
        sx,
        sy - 1,
        mixNum(sx, hx, 0.8),
        mixNum(sy, hy, 0.8) - 2,
        4 * k,
        3 * k,
        c.top,
      )
      ..withAlpha(0.27, () => g.oval(hx + 1, hy + 3, 6 * k, 2, 0))
      ..oval(hx, hy, 5 * k, 3.6 * k, c.skinShade)
      ..oval(hx, hy - 1, 4.6 * k, 3 * k, c.skin);
    for (var q = -2; q < 3; q += 2) {
      g.rect(hx + q * k, hy + 1, 1, 2, c.skinShade);
    }
    if (used && pose.tap > 0 && knock > -1.5) {
      g
        ..rect(hx - 10, hy + 3, 3, 1, Ink.paper)
        ..rect(hx + 8, hy + 3, 3, 1, Ink.paper);
    }
  }
}

/// Mains qui tiennent les cartes pendant que le joueur [i] les regarde.
void drawPeekingHands(Raster g, RoomPlan plan, SceneState s, int i) {
  final who = _people[s.poses[i].look % _people.length];
  final cards = plan.chairs[i].cards;
  for (final e in const [-1, 1]) {
    g
      ..oval(
        cards.x + 2 + e * 11,
        cards.y + 1,
        4.6,
        3.6,
        blend(who.skin, 0x7A2F45, 0.38),
      )
      ..oval(cards.x + 2 + e * 11, cards.y, 4, 3, who.skin);
  }
}

/// Réponse de la main d'un adversaire, [t] secondes après le geste.
void drawReply(
  Raster g,
  RoomPlan plan,
  SceneState s,
  int i,
  PeopleMood m, {
  required double t,
}) {
  final pose = s.poses[i];
  if (t < 0 || t > 1.8 || pose.gone || pose.peek > 0.01 || pose.arm > 0.01) {
    return;
  }
  final chair = plan.chairs[i];
  final who = _people[pose.look % _people.length];
  final q = easeOut(clip(min(t / 0.3, (1.8 - t) / 0.3)));
  final e = -chair.side;
  final k = chair.scale;
  final x = chair.x + e * 21 * k;
  final y = chair.y - q * 20;
  final shade = blend(who.skin, 0x7A2F45, 0.38);
  final hx = x + e * 3 + (m.calm ? 0 : sin(m.now * 11) * 3);
  final sx = chair.x + e * 19 * k;
  g
    ..limb(sx, chair.y + 2, x + e * 3, y + 5, 5, 4, darker(who.top))
    ..limb(sx, chair.y + 1, x + e * 3, y + 4, 4, 3, who.top)
    ..oval(hx, y, 4.4, 4.2, shade)
    ..oval(hx - 0.5, y - 0.5, 3.8, 3.6, who.skin);
  for (var n = 0; n < 4; n++) {
    g.limb(
      hx - 4 + n * 2.7,
      y - 1,
      hx - 6 + n * 4,
      y - 8 + (n - 1.5).abs(),
      1.3,
      1.2,
      n.isOdd ? who.skin : shade,
    );
  }
  g.limb(hx - e * 3, y + 1, hx - e * 8, y - 3, 1.4, 1.2, who.skin);
}

/// Éclair en zigzag, pour les fissures.
void drawCrack(
  Raster g,
  num x,
  num y,
  num angle,
  int count,
  num length,
  int color,
) {
  const jag = [0, 3, -1, 2, -3, 1, 4, -2];
  var u = x.toDouble();
  var v = y.toDouble();
  for (var i = 0; i < count; i++) {
    final b = angle + jag[(i * 3 + count) & 7] * 0.16;
    final nu = u + cos(b) * length;
    final nv = v + sin(b) * length;
    g.limb(u, v, nu, nv, max(0.8, 2 - i * 0.5), 0.8, color);
    u = nu;
    v = nv;
  }
}

/// Chaise vide, avec ce que la créature a laissé.
void drawEmptyChair(Raster g, Chair chair, Creature? relic) {
  final x = chair.x;
  final y = chair.y;
  g
    ..oval(x, y - 26, 17, 14, 0x4A2822)
    ..oval(x, y - 27, 16, 13, 0xA4643F)
    ..oval(x, y - 26, 12, 9, 0x6A3828)
    ..rect(x - 16, y - 24, 4, 30, 0x7C452D)
    ..rect(x + 12, y - 24, 4, 30, 0x7C452D);
  for (var n = -7; n < 9; n += 7) {
    g.rect(x + n - 1, y - 32, 3, 34, 0x8A5135);
  }
  if (relic == null) return;
  drawCrack(g, x - 2, y - 58, 1.4, 6, 6, 0x140C1C);
  drawCrack(g, x - 2, y - 58, 0.6, 3, 5, 0x140C1C);
  final earth = relic == Creature.rex;
  g
    ..oval(x, y - 3, 15, 6, earth ? 0x6D4430 : relic.far)
    ..oval(x - 2, y - 5, 12, 4, earth ? 0x8A5A3C : relic.near);
  switch (relic) {
    case Creature.kraken:
      g
        ..oval(x + 2, y - 7, 5, 2.4, 0xE5533D)
        ..poly([x - 2, y - 7, x - 7, y - 10, x - 7, y - 4], 0xE5533D)
        ..rect(x + 4, y - 8, 1, 1, 0xFFFFFF);
    case Creature.worm:
      g.poly([x - 12, y - 4, x, y - 14, x + 12, y - 4], relic.near);
    case Creature.flower:
      for (final n in const [-8, 0, 8]) {
        g.limb(x + n, y - 4, x + n * 1.4, y - 18, 1.6, 1, 0x3A1524);
      }
    case Creature.saucer:
      for (final n in const [-9, 0, 9]) {
        g.rect(x + n, y - 8, 2, 2, relic.rim);
      }
    case Creature.rex:
      for (final n in const [-6, 0, 6]) {
        g.poly([
          x + n - 2,
          y - 4,
          x + n + 2,
          y - 4,
          x + n * 1.6,
          y - 12,
        ], 0x3A2020);
      }
  }
}
