import 'dart:math';

import '../../../../network/protocol/player_style.dart';
import 'people.dart';
import 'pixel_props.dart';
import 'raster.dart';
import 'scene_state.dart';

/// Créatures qui emportent les éliminés : la faille s'ouvre, le mur bascule,
/// la créature attrape le joueur et repart avec lui.
///
/// Les dessins suivent l'avancement `t` de l'élimination, de 0 à 1.
final class CreatureArt {
  /// Crée les dessins.
  CreatureArt(this.plan, this.props) : _layer = Raster(plan.width, plan.height);

  /// Placement.
  final RoomPlan plan;

  /// Cartes et jetons.
  final Props props;

  final Raster _layer;

  int get _w => plan.width;
  int get _h => plan.height;

  static const _jag = [0, 3, -1, 2, -3, 1, 4, -2];

  /// Faille ouverte à [o] (0 à 1) sur l'univers de [k].
  void _rift(
    Raster g,
    double cx,
    double cy,
    double hw,
    double hh,
    double o,
    Creature k,
    double now,
  ) {
    if (o <= 0) return;
    final n = px(hh * min(1, o * 1.6));
    if (n <= 0) return;
    double half(int j) {
      final v = (j / n).abs();
      return hw * o * (1 - pow(v, 1.6)) +
          (1 - v) * _jag[((j / 4).floor() + 40) & 7] * o;
    }

    double center(int j) => cx + _jag[((j / 5).floor() + 41) & 7] * o;
    for (var i = 0; i < 6; i++) {
      final a = i * 1.05 + 0.4;
      drawCrack(
        g,
        cx + cos(a) * hw * o * 0.7,
        cy + sin(a) * n * 0.7,
        a,
        (1 + o * 3).floor(),
        5 + hh * 0.12,
        0x140C1C,
      );
    }
    for (var j = -n; j < n; j++) {
      final u = half(j);
      g.rect(center(j) - u - 2, cy + j, u * 2 + 4, 1, k.rim);
    }
    for (var j = -n + 1; j < n - 1; j++) {
      final u = half(j);
      final v = ((j + n) / (2 * n) * 6 + (j.isOdd ? 0.5 : 0)).floor() / 6;
      final depth = k == Creature.worm ? (v < 0.55 ? v * 0.4 : 1) : v;
      g.rect(center(j) - u, cy + j, u * 2, 1, blend(k.near, k.far, depth));
    }
    final speed = switch (k) {
      Creature.kraken => -14,
      Creature.saucer => 0,
      _ => 6,
    };
    for (var i = 0; i < 14; i++) {
      final j = px((i * 37 + now * speed * (1 + i % 3)) % (2 * n) - n);
      final u = half(j) - 2;
      if (u <= 2) continue;
      final size = i % 3 == 0 ? 2 : 1;
      g.rect(
        center(j) + ((i * 29) % 19 / 9.5 - 1) * u * 0.9,
        cy + j,
        size,
        size,
        k == Creature.saucer ? 0xFFF6E2 : k.rim,
      );
    }
  }

  double _inside(num x, int margin) => clip(x, margin, _w - margin);

  /// Signes sur le mur, avant qu'il tombe, puis faille qui se referme.
  void drawOnWall(Raster g, SceneState s, double now) {
    final fx = s.abduction;
    if (fx == null) return;
    final k = fx.creature;
    final q = fx.t;
    final chair = plan.chairs[fx.seat];
    final x = chair.x;
    final y = chair.y;
    final l = plan.window;
    final early = q < 0.5;
    final open = early ? easeOut(span(q, 0.03, 0.13)) : 1 - span(q, 0.93, 0.98);
    final signs = early ? span(q, 0, 0.08) : 1 - span(q, 0.95, 1);
    switch (k) {
      case Creature.kraken:
        _flood(g, early ? span(q, 0, 0.13) : 1 - span(q, 0.93, 1), now);
        for (var i = 0; i < 9; i++) {
          final drop = plan.top * 0.7 * signs * ((i * 7 % 5 + 2) / 6);
          g.rect((i * 47 + 13) % _w, 0, 1, drop, 0x9FE0E8);
        }
      case Creature.flower:
        const bulbs = [0xE5533D, 0xFFD25E, 0x5FC0D0, 0x8FD67A];
        for (var i = 6; i < _w; i += 11) {
          if (i / _w >= signs * 1.2) continue;
          final v = plan.top - 34 + px(sin(i * 0.12) * 3);
          g.rect(i - 5, v - 3, 11, 1, 0x20302C);
          final on = (now * 9 + i * 7.3).floor() % 3 != 0;
          g.rect(i - 1, v - 1, 3, 4, on ? bulbs[(i ~/ 11) % 4] : 0x3A3040);
          if (on) g.rect(i, v, 1, 1, 0xFFFFFF);
        }
        for (var i = 0; i < 7; i++) {
          drawCrack(g, x, y - 40, i * .9 + .2, (open * 9).floor(), 9, 0x3A1524);
        }
      case Creature.worm:
        for (var i = 0; i < 8; i++) {
          final u = (i * 53 + 21) % _w;
          for (var v = 0; v < plan.top; v += 2) {
            if ((v + (now * 60).floor() + i * 5) % 7 >= 4 * signs) continue;
            final c = i.isOdd ? 0xF6B36A : 0xD98A45;
            g.rect(u + (v >> 1) % 3, v, 2, 2, c);
          }
        }
      case Creature.rex when q < 0.3:
        // Un œil passe à la fenêtre.
        final e = sin(span(q, 0.01, 0.2) * pi);
        if (e > 0.2) {
          g.rect(l.x, l.y, l.w, l.h, 0x4D7A42);
          for (var i = 0; i < 60; i++) {
            g.rect(
              l.x + (i * 31) % l.w,
              l.y + (i * 17) % l.h,
              3,
              2,
              i.isOdd ? 0x3B6236 : 0x6A9A55,
            );
          }
          final ex = l.x + l.w / 2;
          final ey = l.y + l.h * 0.55;
          final eh = px(l.h * 0.3 * e);
          g
            ..oval(ex, ey, 28, eh + 3, 0x2B4A2B)
            ..oval(ex, ey, 25, eh, 0xF2C14E)
            ..oval(ex, ey, 17, eh * 0.8, 0xFFD97A)
            ..oval(ex + sin(now * 3) * 7, ey, 3.5, eh * 0.95, 0x1C1420);
        }
      case Creature.rex || Creature.saucer:
    }
    if (fx.seat == 0) return;
    switch (k) {
      case Creature.saucer:
        _rift(g, x.toDouble(), 3, 38, 15, open, k, now);
      case Creature.rex:
        _rift(
          g,
          _inside(x + chair.side * 44, 26),
          y - 38,
          20,
          36,
          open,
          k,
          now,
        );
      case Creature.worm:
        _rift(g, _inside(x, 24), y - 36, 40, 40, open, k, now);
      case Creature.kraken || Creature.flower:
        _rift(g, _inside(x, 24), y - 42, 28, 42, open, k, now);
    }
  }

  /// L'eau monte dans la fenêtre.
  void _flood(Raster g, double level, double now) {
    final l = plan.window;
    final h = px(l.h * level);
    if (h <= 2) return;
    for (var i = 0; i < l.w; i++) {
      final v = min(l.h, h + px(sin(i * 0.25 + now * 4) * 1.5));
      g
        ..withAlpha(0.86, () => g.rect(l.x + i, l.y + l.h - v, 1, v, 0x1F6F9A))
        ..rect(l.x + i, l.y + l.h - v, 1, 2, 0x9FE0E8);
    }
    if (h <= 20) return;
    for (var i = 0; i < 3; i++) {
      final x = l.x + (i * 31 + now * 14) % (l.w - 10);
      final y = l.y + l.h - 12 - i * 11;
      if (y <= l.y + l.h - h + 4) continue;
      final c = i.isOdd ? 0xFFD25E : 0xE5533D;
      g
        ..oval(x + 4, y, 4, 2, c)
        ..poly([x, y, x - 4, y - 3, x - 4, y + 3], c);
    }
  }

  /// Ce qui se dresse derrière les joueurs, une fois le mur tombé.
  void drawBehind(Raster g, SceneState s) {
    final fx = s.abduction;
    if (fx == null || fx.seat == 0 || fx.creature != Creature.worm) return;
    final q = fx.t;
    final out = ease(span(q, 0.25, 0.48)) * (1 - ease(span(q, 0.76, 0.87)));
    if (out <= 0) return;
    final chair = plan.chairs[fx.seat];
    final x = chair.x;
    final cy = chair.y + 62 - out * 92;
    g.rect(x - 30, cy, 60, _h, 0x8A5A3C);
    for (var v = 0; v < 120; v += 8) {
      g.rect(x - 30, cy + v, 60, 2, 0x6D4430);
    }
    g
      ..rect(x - 30, cy, 9, _h, 0xA8744C)
      ..oval(x, cy, 37, 33, 0x6D4430)
      ..oval(x, cy - 1, 35, 31, 0xB98258)
      ..oval(x, cy, 30, 26, 0x7C3A34)
      ..oval(x, cy + 1, 26, 22, 0x2A1018);
    final closing = 1 - span(q, 0.66, 0.76) * 0.8;
    for (var r = 0; r < 2; r++) {
      for (var i = 0; i < 18; i++) {
        final a = i / 18 * 2 * pi + r * 0.17;
        final r0 = 26 - r * 8;
        final r1 = r0 - 7 * (2 - closing);
        g.poly([
          x + cos(a - 0.1) * r0, cy + 1 + sin(a - 0.1) * r0 * 0.85, //
          x + cos(a + 0.1) * r0, cy + 1 + sin(a + 0.1) * r0 * 0.85,
          x + cos(a) * r1, cy + 1 + sin(a) * r1 * 0.85,
        ], r == 1 ? 0xD8C8A0 : Ink.paper);
      }
    }
  }

  /// Dessine [paint] à part, puis le recopie réduit à [scale] vers ([x], [y]).
  void _shrink(
    Raster g,
    num x,
    num y,
    double scale,
    void Function(Raster g) paint, {
    double dx = 0,
    double dy = 0,
  }) {
    if (scale <= 0.02) return;
    _layer.clear();
    paint(_layer);
    g.image(
      _layer,
      x - x * scale + dx,
      y - y * scale + dy,
      w: _w * scale,
      h: _h * scale,
    );
  }

  /// Le joueur et ce qui l'attrape.
  void drawGrab(Raster g, SceneState s, PeopleMood mood) {
    final fx = s.abduction;
    if (fx == null || fx.seat == 0) return;
    final now = mood.calm ? 0.0 : mood.now;
    void victim(Raster g) {
      if (fx.t < 0.86) drawPerson(g, plan, s, fx.seat, mood);
    }

    final chair = plan.chairs[fx.seat];
    switch (fx.creature) {
      case Creature.kraken:
        _kraken(g, chair, fx.t, now, victim);
      case Creature.flower:
        _flower(g, chair, fx.t, now, victim);
      case Creature.saucer:
        _saucer(g, chair, fx.t, now, victim, s.poses[fx.seat].style);
      case Creature.worm:
        final cy = chair.y + 62 - ease(span(fx.t, 0.25, 0.48)) * 92;
        final sink = ease(span(fx.t, 0.54, 0.72));
        if (sink < 1) {
          _shrink(
            g,
            chair.x,
            cy,
            1 - sink * 0.97,
            victim,
            dx: sin(now * 20) * 2 * span(fx.t, 0.45, 0.54) * (1 - sink),
          );
        }
        if (fx.t > 0.42 && fx.t < 0.9) {
          for (var i = 0; i < 16; i++) {
            final v = (now * 1.3 + i * 0.21) % 1;
            final a = -pi / 2 + (i / 15 - 0.5) * 2.4;
            g.rect(
              chair.x + cos(a) * (28 + v * 30),
              chair.y - 6 + sin(a) * v * 34 + v * v * 34,
              2,
              2,
              i.isOdd ? 0xF6B36A : 0xD98A45,
            );
          }
        }
      case Creature.rex:
        _rex(g, chair, fx.t, now, victim);
    }
  }

  void _kraken(
    Raster g,
    Chair chair,
    double q,
    double now,
    void Function(Raster g) victim,
  ) {
    final x = chair.x;
    final y = chair.y;
    final out = easeOut(span(q, 0.27, 0.5));
    final pull = ease(span(q, 0.62, 0.84));
    final wiggle = sin(now * 5) * 3;
    final cx = _inside(x, 24);
    final cy = y - 42;
    const c = 0xA8456A;
    final dark = darker(c, 0.12);
    const cups = 0xFFD0C0;
    _shrink(
      g,
      cx,
      cy,
      1 - pull * 0.96,
      dx: sin(now * 22) * 2 * span(q, 0.5, 0.6) * (1 - pull),
      (g) {
        g.curve(
          (cx - 6, cy),
          (x - 52, cy - 20 + wiggle),
          (x - 20, y - 26),
          7,
          3,
          c,
          to: out,
          dots: cups,
        );
        victim(g);
        if (out <= 0) return;
        g
          ..curve(
            (cx + 4, cy - 4),
            (x + 52, y - 30 - wiggle),
            (x - 17, y - 17),
            8,
            3,
            c,
            to: out,
            dots: cups,
          )
          ..curve(
            (cx - 4, cy + 6),
            (x - 50, y - 6 + wiggle),
            (x + 18, y - 9),
            7,
            3,
            dark,
            to: out,
            dots: cups,
          )
          ..curve(
            (cx + 8, cy - 12),
            (x + 36, cy - 34 + wiggle),
            (x + 15, y - 24),
            5,
            2,
            dark,
            to: out,
            dots: cups,
          );
      },
    );
  }

  void _flower(
    Raster g,
    Chair chair,
    double q,
    double now,
    void Function(Raster g) victim,
  ) {
    final x = chair.x;
    final y = chair.y;
    final out = easeOut(span(q, 0.22, 0.42));
    final pull = ease(span(q, 0.66, 0.84));
    final open = easeOut(span(q, 0.4, 0.54));
    final cx = _inside(x, 24);
    final cy = y - 42;
    const body = 0x5A4650;
    void head(Raster g) {
      final hy = y - 68;
      g
        ..limb(x, y - 20, x, hy + 4, 17, 7, darker(body, 0.35))
        ..limb(x - 1, y - 20, x - 1, hy + 4, 14, 5, body);
      for (var i = 0; i < 5; i++) {
        g.rect(x - 9, y - 52 + i * 5, 18, 1, darker(body, 0.4));
      }
      for (var i = 0; i < 5; i++) {
        final a = i * 2 * pi / 5 - pi / 2 + sin(now * 6) * 0.05;
        final r = 6 + open * 15;
        final u = cos(a);
        final v = sin(a) * 0.85;
        g
          ..limb(
            x,
            hy,
            x + u * r,
            hy + v * r,
            5 + open * 2,
            2 + open * 3.5,
            darker(body, 0.2),
          )
          ..limb(
            x,
            hy,
            x + u * (r - 1),
            hy + v * (r - 1),
            4 + open,
            open * 3.6 + 1,
            open > 0.3 ? 0xC8414F : body,
          );
        if (open > 0.4) {
          for (var t = 5; t < r; t += 4) {
            g.rect(x + u * t, hy + v * t, 1, 2, Ink.paper);
          }
        }
      }
      if (open > 0.3) {
        g.oval(x, hy, 5 * open, 4.4 * open, 0x2A0A18);
        for (var i = 0; i < 8; i++) {
          final a = i * pi / 4;
          g.rect(x + cos(a) * 4, hy + sin(a) * 3.4, 1, 1, Ink.paper);
        }
      } else {
        g.oval(x, hy, 7, 8, body);
      }
    }

    void claws(Raster g) {
      final grip = span(q, 0.44, 0.6);
      for (final n in const [-1, 1]) {
        final ax = x + n * (34 - grip * 4);
        final ay = mixNum(y - 54, y - 32, grip) - 4;
        final hx = x + n * mixNum(34, 15, grip);
        final hy = mixNum(y - 60, y - 17, grip);
        g
          ..limb(x + n * 14, y - 44, ax, ay, 4, 3.4, darker(body, 0.2))
          ..limb(ax, ay, hx, hy, 3.4, 3, body);
        for (var i = 0; i < 3; i++) {
          g.limb(
            hx,
            hy,
            hx - n * 7,
            mixNum(y - 68, y - 20, grip) + i * 4,
            1.8,
            0.9,
            0x2F222C,
          );
        }
      }
    }

    // La fleur sort seule de la faille, puis attrape.
    if (q < 0.44) {
      _shrink(g, cx, cy, out <= 0 ? 0 : 0.25 + out * 0.75, (g) {
        head(g);
        claws(g);
      });
      victim(g);
      return;
    }
    _shrink(
      g,
      cx,
      cy,
      1 - pull * 0.96,
      dx: sin(now * 24) * 2 * span(q, 0.56, 0.66) * (1 - pull),
      (g) {
        head(g);
        victim(g);
        claws(g);
      },
    );
  }

  void _saucer(
    Raster g,
    Chair chair,
    double q,
    double now,
    void Function(Raster g) victim,
    PlayerStyle style,
  ) {
    final x = chair.x;
    final y = chair.y;
    final out = easeOut(span(q, 0.18, 0.36)) * (1 - ease(span(q, 0.79, 0.87)));
    final sy = -26 + out * (plan.portrait ? 84 : 72);
    final beam = span(q, 0.36, 0.44) * (1 - span(q, 0.8, 0.84));
    final up = ease(span(q, 0.46, 0.8));
    if (beam > 0) {
      g
        ..withAlpha(
          0.3 * beam,
          () => g.poly([
            x - 10, sy + 4, x + 10, sy + 4, x + 30, y + 4, x - 30, y + 4, //
          ], 0xB8FFCF),
        )
        ..withAlpha(0.4 * beam, () {
          for (var i = 0; i < 7; i++) {
            final v = (i / 7 - now * 0.5) % 1;
            final hw = mixNum(10, 30, v);
            g.rect(x - hw, mixNum(sy + 4, y + 4, v), hw * 2, 2, 0xE6FFF0);
          }
        });
      for (var i = 0; i < 5; i++) {
        final v = (i * 0.23 + now * 0.18) % 1;
        final at = mixNum(y, sy + 8, v);
        if (i.isOdd) {
          final values = props.denominations;
          props.chip(
            g,
            values[i % values.length],
            x + sin(i * 2 + now * 2) * 16 * (1 - v),
            at,
            style: style,
          );
        } else {
          g.image(
            props.backOf(13, 10, style),
            x + cos(i * 3 + now * 2) * 18 * (1 - v) - 6,
            at,
          );
        }
      }
    }
    _shrink(
      g,
      x,
      y - 26,
      1 - up * 0.85,
      victim,
      dx: sin(now * 5) * 3 * span(q, 0.44, 0.5) * (1 - up),
      dy: (sy + 10 - (y - 26)) * up,
    );
    g
      ..oval(x, sy - 5, 14, 11, 0x2F6F86)
      ..oval(x - 1, sy - 6, 12, 9, 0x8FD8E6)
      ..oval(x, sy - 6, 5, 5.5, 0x7FC46A)
      ..rect(x - 3, sy - 8, 2, 3, 0x1C1420)
      ..rect(x + 1, sy - 8, 2, 3, 0x1C1420)
      ..oval(x, sy + 1, 31, 8, 0x4A5570)
      ..oval(x, sy - 1, 31, 7, 0xA9B6C8)
      ..oval(x - 4, sy - 3, 22, 3, 0xDBE4EE);
    for (var i = -2; i < 3; i++) {
      final on = ((now * 8).floor() + i) % 3 != 0;
      g.rect(x + i * 11 - 1, sy + 2 - i.abs(), 3, 2, on ? Ink.gold : 0xE5533D);
    }
  }

  void _rex(
    Raster g,
    Chair chair,
    double q,
    double now,
    void Function(Raster g) victim,
  ) {
    final x = chair.x;
    final y = chair.y;
    final d = chair.side;
    final rx = _inside(x + d * 44, 26);
    final ry = y - 38;
    final out = easeOut(span(q, 0.3, 0.44));
    if (out <= 0) {
      victim(g);
      return;
    }
    final bite = span(q, 0.5, 0.56);
    final pull = ease(span(q, 0.64, 0.84));
    final o =
        (3 + sin(now * 4) * 1.5 + span(q, 0.42, 0.5) * 15) * (1 - bite * 0.85);
    final hx = mixNum(rx, x + d * 26, out);
    final hy = mixNum(ry, y - 19, out);
    double at(num u) => hx - d * u;
    const c = 0x64924C;
    const dark = 0x3F6638;
    const pale = 0x8DBA68;
    void draw(Raster g) {
      // Points de la tête, le museau vers le joueur.
      void poly(List<num> points, int color) => g.poly([
        for (final (i, v) in points.indexed) i.isEven ? at(v) : hy + v,
      ], color);
      g
        ..limb(rx, ry + 4, at(-8), hy, 17, 14, dark)
        ..limb(rx, ry + 2, at(-8), hy - 2, 15, 12, c);
      poly([
        -10, 6, 8, 7 + o * .4, 36, 5 + o, 37, 9 + o, 30, 13 + o, //
        6, 15 + o * .5, -12, 13,
      ], dark);
      poly([
        -10, 6, 8, 7 + o * .4, 36, 5 + o, 36, 7 + o, 6, 11 + o * .5, -10, 10, //
      ], c);
      poly([2, 4, 32, 2, 32, 5 + o, 4, 7 + o * .4], 0x7A2338);
      victim(g);
      for (var i = 0; i < 6; i++) {
        final u = 8 + i * 5;
        final v = o * (0.35 + u * 0.017);
        poly([u - 2, 6 + v, u + 2, 6 + v, u, 1 + v], Ink.paper);
      }
      poly([
        -16, -12, -6, -19, 6, -19, 12, -14, 30, -12, 40, -7, 42, 1, 36, 4, //
        10, 5, -12, 8, -18, 0,
      ], dark);
      poly([
        -14, -12, -6, -17, 6, -17, 12, -12, 30, -10, 39, -6, 40, 0, 34, 2, //
        10, 3, -12, 5, -16, -2,
      ], c);
      poly([-6, -17, 6, -17, 10, -14, -8, -14], pale);
      poly([14, -11, 30, -9, 37, -6, 14, -8], pale);
      for (var i = 0; i < 4; i++) {
        final u = i * 4;
        poly([-12 + u, -8, -10 + u, -8, -9 + u, 2, -11 + u, 2], dark);
      }
      for (var i = 0; i < 8; i++) {
        final u = 8 + i * 4;
        poly([u - 2, 3, u + 2, 3, u, 8], Ink.paper);
      }
      g
        ..oval(at(4), hy - 10, 4, 3.5, 0x24331F)
        ..oval(at(4), hy - 10, 3, 2.6, 0xF2C14E)
        ..rect(at(4), hy - 12, 1, 4, 0x1C1420)
        ..rect(at(36) - 1, hy - 5, 2, 2, 0x24331F);
      poly([-1, -14, 9, -12, 9, -14, 0, -17], dark);
    }

    _shrink(
      g,
      rx,
      ry,
      1 - pull * 0.96,
      draw,
      dx: sin(now * 22) * 3 * span(q, 0.55, 0.6) * (1 - pull),
    );
  }

  /// Lumière sur toute la salle ; et, quand c'est moi l'éliminé, la faille qui
  /// s'ouvre sous mes yeux.
  void drawInFront(Raster g, SceneState s, double now, {required bool calm}) {
    final fx = s.abduction;
    if (fx == null) return;
    final k = fx.creature;
    final q = fx.t;
    final e = span(q, 0, 0.1) * (1 - span(q, 0.9, 1));
    final flicker = !calm && (now * 11).floor() % 5 == 0;
    final (color, alpha) = switch (k) {
      Creature.flower => (0x26061A, flicker ? 0.4 : 0.16),
      Creature.kraken => (0x0C2F55, 0.12),
      Creature.saucer => (0x0B1A3A, 0.14),
      Creature.worm => (0xD98A45, 0.1),
      Creature.rex => (0x12331F, 0.1),
    };
    g.withAlpha(alpha * e, () => g.rect(0, 0, _w, _h, color));
    if (fx.seat != 0) return;
    final o = ease(span(q, 0.3, 0.8));
    _rift(
      g,
      plan.cx,
      plan.boardY + 20,
      _w * 0.75 * o,
      _h * 0.8 * min(1, o * 1.1),
      min(1, o * 1.2),
      k,
      now,
    );
    final b = span(q, 0.5, 0.62);
    if (b <= 0) return;
    final y = plan.boardY - 6;
    final r = plan.portrait ? 22 : 26;
    final lid = calm || now % 2.4 > 0.12 ? 1.0 : 0.1;
    for (final n in const [-1, 1]) {
      final x = plan.cx + n * r * 1.6;
      g
        ..oval(x, y, r, r * .62 * b * lid, 0x140C1C)
        ..oval(x, y, r - 3, (r * .62 - 2) * b * lid, k.rim)
        ..oval(x + sin(now * 2) * 3, y, 3.5, (r * .62 - 3) * b * lid, 0x140C1C);
    }
    for (var i = 0; i < 11; i++) {
      final u = plan.cx + (i - 5) * r * 0.55;
      g.poly([
        u - r * .28,
        y + r + 4,
        u + r * .28,
        y + r + 4,
        u,
        y + r + 4 + 12 * b, //
      ], Ink.paper);
    }
  }
}
