import 'dart:math';

import '../../../../network/network.dart' show TableGesture;
import 'people.dart';
import 'raster.dart';
import 'room_acts.dart';
import 'scene_state.dart';

/// Temps pendant lequel la fumée d'un adversaire monte encore.
const _smokeLength = 3.2;

/// Durée d'un geste vu chez un adversaire, en secondes.
double seenLength(TableGesture k) => switch (k) {
  TableGesture.smoke => RoomActs.puffLength + _smokeLength,
  TableGesture.drink => RoomActs.sipLength,
  TableGesture.burp => 1.2,
  _ => Gesture.values.byName(k.name).length,
};

/// Côté de la main levée : vers l'extérieur, sauf au bout de la table où
/// elle sortirait de l'image.
int _sideOf(Chair chair) => chair.outer ? chair.side : -chair.side;

/// Vrai si le joueur [i] a les mains libres pour un geste.
bool _free(SceneState s, int i) {
  final pose = s.poses[i];
  return !pose.gone && pose.peek <= 0.3 && pose.arm <= 0.01 && pose.tap <= 0;
}

/// Mains occupées par le geste [k] du joueur [i], [t] secondes après son
/// début : elles ne sont pas posées sur la table.
Set<int> busyHands(
  RoomPlan plan,
  SceneState s,
  int i,
  TableGesture k,
  double t,
) {
  if (!_free(s, i) || t < 0 || t > seenLength(k)) return const {};
  return switch (k) {
    TableGesture.burp => const {},
    TableGesture.smoke when t > RoomActs.puffLength => const {},
    TableGesture.clap => const {-1, 1},
    _ => {_sideOf(plan.chairs[i])},
  };
}

/// Partie d'un geste à dessiner : le bras passe derrière les étiquettes, la
/// main devant, sinon celles des voisins la cacheraient.
enum GesturePart {
  /// Bras.
  arm,

  /// Main, objet tenu et fumée.
  hand,
}

/// Geste [k] du joueur [i], [t] secondes après son début.
void drawSeenGesture(
  Raster g,
  RoomPlan plan,
  SceneState s,
  int i,
  TableGesture k, {
  required double t,
  required bool calm,
  required GesturePart part,
}) {
  if (t < 0 || t > seenLength(k) || s.poses[i].gone) return;
  final chair = plan.chairs[i];
  if (k == TableGesture.smoke && t > RoomActs.puffLength) {
    if (!calm && part == GesturePart.hand) {
      _smoke(g, chair, t - RoomActs.puffLength);
    }
    return;
  }
  if (!_free(s, i)) return;
  final hidden = Raster(1, 1);
  _Hand(
    arms: part == GesturePart.arm ? g : hidden,
    g: part == GesturePart.hand ? g : hidden,
    chair: chair,
    c: armColors(s.poses[i]),
    calm: calm,
  ).draw(k, t);
}

/// Volutes soufflées devant le visage.
void _smoke(Raster g, Chair chair, double e) {
  final k = chair.scale;
  final x = chair.x + chair.side * 3 * k;
  final y = chair.y - 29 * k;
  final fade = 1 - span(e, _smokeLength * 0.5, _smokeLength);
  for (var i = 0; i < 12; i++) {
    final v = clip((e - i * 0.07) / (1.9 + (i % 4) * 0.3));
    if (v <= 0 || v >= 1) continue;
    final out = 1 - pow(1 - v, 2);
    g.withAlpha(
      0.55 * (1 - v) * fade,
      () => g.oval(
        x + chair.side * out * 16 + sin(e * 1.6 + i * 2) * 4 * v,
        y - out * (14 + i % 5 * 5),
        2 + out * (5 + i % 3),
        1.6 + out * (4 + i % 2),
        i % 3 == 0 ? 0xF2EEF4 : 0xD8D4DC,
      ),
    );
  }
}

/// Main d'un adversaire pendant un geste.
final class _Hand {
  _Hand({
    required this.arms,
    required this.g,
    required this.chair,
    required this.c,
    required this.calm,
  }) : e = _sideOf(chair),
       k = chair.scale;

  /// Image qui reçoit les bras.
  final Raster arms;

  /// Image qui reçoit les mains.
  final Raster g;
  final Chair chair;
  final ArmColors c;
  final bool calm;

  /// Côté : -1 à gauche, 1 à droite.
  final int e;

  /// Taille du personnage.
  final double k;

  double get _restX => chair.x + e * 20 * k;
  double get _restY => chair.y + 12.0;
  double get _upX => chair.x + e * 24 * k;
  double get _upY => chair.y - 20 * k;

  void draw(TableGesture gesture, double t) {
    final q = ease(clip(min(t / 0.35, (seenLength(gesture) - t) / 0.35)));
    final x = mixNum(_restX, _upX, q);
    final y = mixNum(_restY, _upY, q);
    switch (gesture) {
      case TableGesture.thumb:
        final hop = calm ? 0 : sin(t * 6).abs() * 2 * q;
        final top = y - hop;
        _arm(e, x, top);
        // Un pouce large et court, au bord d'un poing vu de côté.
        final tx = x - e * 2.6 * k;
        final tip = top - 3 - 5 * k * q;
        g
          ..limb(tx, top, tx - e * 0.8, tip, 3 * k, 2.6 * k, c.shade)
          ..limb(tx, top, tx - e * 0.8, tip, 2.2 * k, 1.9 * k, c.skin)
          ..oval(x + e * k, top + 1, 6 * k, 4.8 * k, c.shade)
          ..oval(x + e * k, top + 0.4, 5.4 * k, 4.1 * k, c.skin);
        for (final n in const [-1, 1]) {
          g.rect(
            x + (e > 0 ? 0 : -5) * k,
            top + 0.6 + n * 1.7 * k,
            5 * k,
            1,
            c.shade,
          );
        }
      case TableGesture.wave:
        final sway = calm ? 0.0 : sin(t * 10) * 3 * q;
        _arm(e, x + sway * 0.4, y + 3);
        _palm(x + sway, y, e, sway * 0.12);
      case TableGesture.drum:
        final hy = _restY - 1;
        _arm(e, _restX, hy);
        g
          ..oval(_restX, hy, 5 * k, 3.6 * k, c.shade)
          ..oval(_restX, hy - 1, 4.6 * k, 3 * k, c.skin);
        for (var i = 0; i < 4; i++) {
          final beat = (t - 0.4 - i * 0.085) % 0.5 / 0.5;
          final playing = t > 0.4 && t < 2.4 && !calm;
          final lift = playing ? max(0, cos(beat * pi * 2)) * 4 : 0.0;
          final fx = _restX + (i - 1.5) * 2.6 * k;
          g.limb(fx, hy, fx, hy + 4 - lift, 1.3, 1.1, c.skin);
          if (playing && lift == 0) g.rect(fx - 1, hy + 6, 2, 1, Ink.paper);
        }
      case TableGesture.chip:
        final hx = mixNum(_restX, _upX, q * 0.6);
        final hy = mixNum(_restY, chair.y - 9 * k, q);
        _arm(e, hx, hy);
        _fist(hx, hy);
        if (q < 0.8) return;
        final v = clip((t - 0.45) / 2.6) * 7;
        final r = calm ? 4.0 : max(1, cos(v * pi).abs() * 4);
        final cy = hy - 8 * k - (calm ? 0 : sin(v * pi).abs() * 7);
        g
          ..oval(hx, cy + 1, r + 0.4, 4, 0x7A2A20)
          ..oval(hx, cy, r, 4, 0xE0523E)
          ..oval(hx, cy, r * 0.5, 2, Ink.paper);
      case TableGesture.clap:
        final beat = t > 0.35 && t < 2.05 && !calm
            ? sin((t - 0.42) / 0.27 * pi).abs()
            : 0.6;
        final hy = mixNum(_restY, chair.y - 13 * k, q);
        for (final n in const [-1, 1]) {
          final hx = mixNum(
            chair.x + n * 20 * k,
            chair.x + n * (3 + beat * 8) * k,
            q,
          );
          _arm(n, hx, hy + 3);
          _palm(hx, hy, -n, -n * 0.2);
        }
        if (beat < 0.2 && q > 0.9) {
          for (final n in const [-1, 0, 1]) {
            g.limb(
              chair.x + n * 5,
              hy - 13 * k,
              chair.x + n * 8,
              hy - 17 * k,
              0.7,
              0.7,
              0xFFF3C4,
            );
          }
        }
      case TableGesture.fist:
        final hy = t < 0.45
            ? mixNum(_restY, _upY, ease(clip(t / 0.4)))
            : t < 0.62
            ? mixNum(_upY, _restY, pow(span(t, 0.45, 0.62), 2))
            : _restY;
        _arm(e, _restX, hy);
        _fist(_restX, hy);
        final hit = span(t, 0.62, 0.95);
        if (hit <= 0 || hit >= 1 || calm) return;
        for (var i = 0; i < 6; i++) {
          final a = i * pi / 3;
          g.limb(
            _restX + cos(a) * (8 + hit * 5),
            hy + sin(a) * (5 + hit * 3),
            _restX + cos(a) * (10 + hit * 8),
            hy + sin(a) * (6 + hit * 5),
            0.7,
            0.7,
            Ink.paper,
          );
        }
      case TableGesture.smoke:
        final to = ease(clip(min(t / 0.5, (RoomActs.puffLength - t) / 0.45)));
        final hx = mixNum(_restX, chair.x + e * 10 * k, to);
        final hy = mixNum(_restY, chair.y - 27 * k, to);
        final ember = span(t, 0.75, 1.1) * (1 - span(t, 1.65, 1.8));
        final tipX = hx + e * 5 * k;
        final tipY = hy - 4 * k;
        _arm(e, hx, hy + 2);
        g
          ..limb(hx - e * 6 * k, hy - 1, tipX, tipY, 1.7, 1.7, 0x4E2C1C)
          ..limb(hx - e * 6 * k, hy - 1.6, tipX, tipY - 0.6, 0.9, 0.9, 0x7D4A2C)
          ..withAlpha(0.35 * ember, () => g.oval(tipX, tipY, 6, 5, 0xFF9A3C))
          ..oval(tipX, tipY, 1.8, 1.8, ember > 0.4 ? 0xFFCF6B : 0xE5533D);
        _fist(hx, hy + 2);
      case TableGesture.drink:
        final to = ease(clip(min(t / 0.4, (RoomActs.sipLength - t) / 0.4)));
        final gulp = to > 0.9 && !calm ? sin((t - 0.45) * 10.8).abs() * 1.5 : 0;
        final hx = mixNum(_restX, chair.x + e * 9 * k, to);
        final hy = mixNum(_restY - 3, chair.y - 27 * k, to) - gulp;
        final level = px(5 * k * (1 - span(t, 0.45, 1.65)));
        final w = px(8 * k);
        final h = px(9 * k);
        final gx = px(hx - e * 5 * k - w / 2);
        final gy = px(hy - h / 2);
        _arm(e, hx, hy + 2);
        g.withAlpha(0.35, () => g.rect(gx, gy, w, h, 0xFFFFFF));
        if (level > 0) {
          g
            ..rect(gx + 1, gy + h - 1 - level, w - 2, level, 0xC8702E)
            ..rect(gx + 1, gy + h - 1 - level, w - 2, 1, 0xF0A850);
        }
        g
          ..rect(gx, gy, 1, h, 0xF4FBFF)
          ..rect(gx + w - 1, gy, 1, h, 0xC8DCE4)
          ..rect(gx, gy + h - 1, w, 1, 0xE4F0F4);
        _fist(hx, hy + 1);
      case TableGesture.burp:
        break;
    }
  }

  void _arm(int side, num hx, num hy) {
    final sx = chair.x + side * 21 * k;
    final sy = chair.y + 1;
    arms
      ..limb(sx, sy, hx, hy + 3, 5 * k, 4 * k, c.sleeveShade)
      ..limb(sx, sy - 1, hx, hy + 2, 4 * k, 3 * k, c.sleeve);
  }

  void _fist(num x, num y) {
    g
      ..oval(x, y, 4.8 * k, 4.4 * k, c.shade)
      ..oval(x - 0.5, y - 0.6, 4.2 * k, 3.7 * k, c.skin);
    for (var n = -1; n < 2; n++) {
      g.rect(x + n * 2.4 * k, y, 1, 2, c.shade);
    }
  }

  /// Main ouverte ; [thumb] : côté du pouce.
  void _palm(num x, num y, int thumb, double tilt) {
    g
      ..oval(x, y, 4.6 * k, 4.4 * k, c.shade)
      ..oval(x - 0.5, y - 0.5, 4 * k, 3.8 * k, c.skin);
    for (var n = 0; n < 4; n++) {
      final a = -pi / 2 + (n - 1.5) * 0.2 + tilt;
      final from = x + (n - 1.5) * 2.5 * k;
      final length = (9 - (n - 1.5).abs()) * k;
      g.limb(
        from,
        y - 1,
        from + cos(a) * length,
        y - 1 + sin(a) * length,
        1.4 * k,
        1.2 * k,
        n.isOdd ? c.skin : c.shade,
      );
    }
    g.limb(
      x + thumb * 3 * k,
      y + 1,
      x + thumb * 7 * k,
      y - 3,
      1.4,
      1.2,
      c.skin,
    );
  }
}
