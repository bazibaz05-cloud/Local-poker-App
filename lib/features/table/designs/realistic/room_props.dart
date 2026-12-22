import 'dart:math';

import 'backdrop.dart';
import 'people.dart' show drawCrack;
import 'raster.dart';
import 'room_acts.dart';
import 'scene_state.dart';

/// Objets du décor : fenêtre, bouteilles, radio, coucou, tableau, chat,
/// tableau noir et chandelier.
final class RoomProps {
  /// Crée les objets.
  RoomProps(this.plan, this.backdrop);

  /// Placement.
  final RoomPlan plan;

  /// Décor fixe.
  final Backdrop backdrop;

  /// Nombre de bougies.
  static const candles = 6;

  double _wind(RoomActs acts, double now) =>
      sin(pi * span(now, acts.window, acts.window + 3.2));

  /// Zone du chandelier.
  Box get chandelier => (
    x: px(plan.cx) - 38,
    y: px(plan.portrait ? plan.top * 0.44 : plan.height * 0.17) - 22,
    w: 76,
    h: 32,
  );

  /// Objets qu'on peut toucher, avec leur zone ; `bottle` : numéro.
  List<({RoomObject object, Box box, int? bottle})> targets(
    RoomActs acts, {
    required bool seated,
  }) => [
    if (seated) ...[
      (object: RoomObject.glass, box: plan.glass, bottle: null),
      (object: RoomObject.cigar, box: plan.ashtray, bottle: null),
    ],
    (object: RoomObject.cat, box: plan.cat, bottle: null),
    (object: RoomObject.chandelier, box: chandelier, bottle: null),
    (object: RoomObject.radio, box: plan.radio, bottle: null),
    (object: RoomObject.cuckoo, box: plan.cuckoo, bottle: null),
    (object: RoomObject.slate, box: plan.slate, bottle: null),
    (object: RoomObject.painting, box: plan.painting, bottle: null),
    for (final (i, b) in backdrop.bottles.indexed)
      if (!acts.broken.containsKey(i))
        (
          object: RoomObject.bottle,
          box: (x: b.x, y: b.y, w: b.w, h: b.h),
          bottle: i,
        ),
    (object: RoomObject.window, box: plan.window, bottle: null),
  ];

  /// Tout ce qui est accroché au mur. [clock] : heure réelle du coucou.
  void drawWall(
    Raster g,
    SceneState s,
    RoomActs acts,
    double now,
    DateTime clock, {
    required bool calm,
  }) {
    final w = calm ? 0.0 : now;
    _window(g, acts, now);
    _bottles(g, acts, now, calm: calm);
    _radio(g, acts, w, now, calm: calm);
    _slate(g, s);
    _cuckoo(g, acts, now, clock, calm: calm);
    _painting(g, acts, now, calm: calm);
    final fx = s.abduction;
    if (fx == null || fx.t <= 0.05 || fx.t >= 0.985) {
      _cat(g, acts, now, calm: calm);
    }
    if (fx != null && fx.t < 0.3) {
      for (var i = 0; i < 9; i++) {
        drawCrack(
          g,
          plan.width * (0.06 + i * 0.11),
          (i % 2) * plan.top * 0.5,
          1.2 + (i % 3) * 0.4,
          (span(fx.t, 0.02, 0.13) * 9).floor(),
          10,
          0x140C1C,
        );
      }
    }
  }

  void _window(Raster g, RoomActs acts, double now) {
    final l = plan.window;
    final open = _wind(acts, now);
    const c = 0x8A5135;
    if (open > 0.02) {
      final s = px(l.w / 2 * (1 - open * 0.72));
      g.rect(l.x, l.y, 2, l.h, c);
      for (final right in const [false, true]) {
        final x = right ? l.x + l.w - s : l.x;
        g
          ..rect(x, l.y - open * 3, s, 2, c)
          ..rect(x, l.y + l.h - 2 + open * 3, s, 2, c)
          ..rect(right ? x : x + s - 2, l.y - open * 3, 2, l.h + open * 6, c)
          ..rect(x, l.y + l.h * 0.45, s, 2, c);
      }
    } else {
      g
        ..rect(l.x + l.w / 2 - 1, l.y, 3, l.h, c)
        ..rect(l.x, l.y + l.h * 0.45, l.w, 3, c)
        ..rect(l.x + l.w / 2 - 1, l.y, 1, l.h, 0xB87848);
    }
    g
      ..rect(l.x - 7, l.y + l.h + 3, l.w + 14, 4, 0xA4643F)
      ..rect(l.x - 7, l.y + l.h + 3, l.w + 14, 1, 0xD29A64);
  }

  /// Les bouteilles tombent, se brisent, et reviennent à la main suivante.
  void _bottles(Raster g, RoomActs acts, double now, {required bool calm}) {
    final floor = plan.top + 4;
    for (final (i, b) in backdrop.bottles.indexed) {
      final from = (b.x, b.y, b.w, b.h);
      final at = acts.broken[i];
      if (at == null) {
        g.image(backdrop.shelf, b.x, b.y, from: from);
        continue;
      }
      if (calm) continue;
      const fall = 0.45;
      final e = now - at;
      if (e < fall) {
        final q = e / fall;
        // Une bouteille qui tourne : debout, couchée, puis debout.
        final flat = sin(q * 4).abs() > 0.7;
        final y = b.y + q * q * (floor - b.y - b.h);
        flat
            ? g.rect(b.x - b.h ~/ 2, y + b.h / 2, b.h, b.w, b.color)
            : g.image(backdrop.shelf, b.x, y, from: from);
      } else if (e < fall + 0.6) {
        final q = (e - fall) / 0.6;
        for (var j = 0; j < 9; j++) {
          g.rect(
            b.x + cos(j * 2.1) * q * 20,
            floor - sin(j * 1.7 + 1).abs() * 24 * sin(q * 2.6),
            2,
            2,
            j.isOdd ? 0xCFEEE8 : b.color,
          );
        }
      }
    }
  }

  void _radio(
    Raster g,
    RoomActs acts,
    double w,
    double now, {
    required bool calm,
  }) {
    final r = plan.radio;
    final on = acts.radio > 0;
    final x = r.x;
    final y = r.y - (on && !calm ? px(sin(now * 8).abs()) : 0);
    g
      ..rect(x, y, r.w, r.h, 0x5A3023)
      ..rect(x + 1, y + 1, r.w - 2, r.h - 2, 0xB5603A)
      ..oval(x + 7, y + 8, 5, 5, 0x3A2030)
      ..oval(x + 7, y + 8, 3, 3, on ? 0xE8B84A : 0x6A4A48)
      ..rect(x + 14, y + 3, 8, 4, on ? 0xFFE9A0 : 0x6A5A50)
      ..rect(x + 15 + (on ? now.floor() % 6 : 2), y + 3, 1, 4, 0xC4333F)
      ..rect(x + 14, y + 9, 3, 3, Ink.paper)
      ..rect(x + 19, y + 9, 3, 3, Ink.paper)
      ..limb(x + 20, y, x + 25, y - 9, 0.8, 0.6, 0xC9D2D8);
    if (!on) return;
    for (var i = 0; i < 3; i++) {
      final v = (w * 0.5 + i / 3) % 1;
      final u = x + 6 + i * 6 + sin(w * 3 + i) * 4;
      final z = y - 4 - v * 16;
      g
        ..rect(u, z, 3, 2, Ink.gold)
        ..rect(u + 2, z - 5, 1, 6, Ink.gold);
    }
  }

  /// Petit tableau noir : mon tapis et sa courbe.
  void _slate(Raster g, SceneState s) {
    final (:x, :y, :w, :h) = plan.slate;
    const chalk = 0xE4ECE0;
    const curve = 0xFFE08A;
    g
      ..withAlpha(0.27, () => g.rect(x + 2, y + 2, w, h, 0))
      ..rect(x, y, w, h, 0x7A4A2C)
      ..rect(x, y, w, 1, 0xC08050)
      ..rect(x + 2, y + 2, w - 4, h - 4, 0x23352F);
    for (var i = 0; i < w * h / 60; i++) {
      g.rect(
        x + 3 + (i * 17) % (w - 7),
        y + 3 + (i * 11) % (h - 7),
        2,
        1,
        0x2D433C,
      );
    }
    final mine = s.seated ? s.poses[0].stack : s.startingStack;
    final all = s.history.isEmpty ? [mine] : s.history;
    final values = all.sublist(max(0, all.length - (w - 10) ~/ 3));
    final top = max(1, [s.startingStack, ...values].reduce(max) * 1.1);
    g.text('$mine', x + 5, y + 4, curve);
    final base = y + h - 5;
    final height = h - 20;
    double at(int i) =>
        x + 6 + (values.length > 1 ? i / (values.length - 1) : 0) * (w - 13);
    double level(int v) => base - 1 - v / top * height;
    g
      ..rect(x + 5, y + 13, 1, base - y - 13, chalk)
      ..rect(x + 5, base, w - 10, 1, chalk);
    for (var i = x + 7; i < x + w - 6; i += 4) {
      g.rect(i, level(s.startingStack), 2, 1, 0x7F968C);
    }
    if (values.length < 2) {
      g.rect(x + 6, level(values.first) - 1, 3, 3, curve);
    }
    for (var i = 1; i < values.length; i++) {
      g.limb(
        at(i - 1),
        level(values[i - 1]),
        at(i),
        level(values[i]),
        0.8,
        0.8,
        curve,
      );
    }
    g
      ..rect(x + 3, y + h, w - 6, 2, 0x5A3023)
      ..rect(x + w - 16, y + h - 2, 6, 2, 0xFFFFFF)
      ..rect(x + w - 24, y + h - 2, 4, 2, 0xFF9A8A);
  }

  void _cuckoo(
    Raster g,
    RoomActs acts,
    double now,
    DateTime clock, {
    required bool calm,
  }) {
    final x = plan.cuckoo.x;
    final y = plan.cuckoo.y;
    final e = now - acts.cuckoo;
    final out = e < 2.4 ? sin(e * 3.9).abs() : 0.0;
    final cx = x + 9;
    final cy = y + 14;
    final hour = (clock.hour % 12 + clock.minute / 60) * pi / 6 - pi / 2;
    final minute = clock.minute * pi / 30 - pi / 2;
    g
      ..poly([x - 3, y + 8, cx, y - 2, x + 21, y + 8], 0x5A3023)
      ..rect(x, y + 7, 18, 15, 0x8A5135)
      ..rect(x, y + 7, 18, 1, 0xB87848)
      ..oval(cx, cy + 1, 6, 6, Ink.paper)
      ..limb(
        cx,
        cy + 1,
        cx + cos(hour) * 2.6,
        cy + 1 + sin(hour) * 2.6,
        0.7,
        0.7,
        0x3A2030,
      )
      ..limb(
        cx,
        cy + 1,
        cx + cos(minute) * 4.6,
        cy + 1 + sin(minute) * 4.6,
        0.6,
        0.6,
        0xB5342F,
      )
      ..rect(cx - 3, y + 2, 6, 5, 0x2A1F2C);
    if (out > 0.1) {
      g
        ..oval(cx + out * 5, y + 5 - out, 4, 3.4, Ink.gold)
        ..rect(cx + out * 5 + 3, y + 4 - out, 3, 2, 0xE5533D)
        ..rect(cx + out * 5 + 1, y + 3 - out, 1, 1, 0x2A1F2C);
    }
    final swing = calm ? 0.0 : sin(now * 3) * 4;
    g
      ..limb(cx, y + 22, cx + swing, y + 30, 0.6, 0.6, 0xC08050)
      ..oval(cx + swing, y + 31, 2.5, 2.5, 0xF2C14E);
  }

  void _painting(Raster g, RoomActs acts, double now, {required bool calm}) {
    final x = plan.painting.x;
    final y = plan.painting.y;
    final blink = now - acts.paintedAt < 0.5 || !calm && now % 5.3 < 0.14;
    g
      ..rect(x - 2, y - 2, 26, 30, 0x8A5A22)
      ..rect(x - 1, y - 1, 24, 28, 0xF2C14E);
    final canvas = Raster.draw(22, 26, (g) {
      g.rect(0, 0, 22, 26, const [0x7A3A48, 0x2F5A78, 0x3F4F5A][acts.painting]);
      const cx = 11;
      final skeleton = acts.painting == 2;
      switch (acts.painting) {
        case 0:
          // Un chien au chapeau vert.
          g
            ..oval(cx, 26, 10, 8, 0x3E4456)
            ..oval(cx - 8, 12, 3, 6, 0x7A4A30)
            ..oval(cx + 8, 12, 3, 6, 0x7A4A30)
            ..oval(cx, 12, 7, 8, 0xB87848)
            ..oval(cx, 16, 4.5, 4, 0xF0D8B0)
            ..oval(cx, 14, 2, 1.6, 0x2A1F2C)
            ..rect(cx - 9, 4, 18, 2, 0x3F8F56)
            ..oval(cx, 4, 6, 3, 0x3F8F56);
        case 1:
          // Un roi.
          g
            ..oval(cx, 27, 11, 8, 0xC4333F)
            ..rect(cx - 9, 20, 18, 3, Ink.paper)
            ..oval(cx, 13, 6, 7, 0xEEBD97)
            ..oval(cx, 19, 5, 4, 0xE8E0D0)
            ..poly([
              cx - 7, 7, cx - 7, 1, cx - 3, 4, cx, 0, cx + 3, 4, cx + 7, 1, //
              cx + 7, 7,
            ], Ink.gold);
        default:
          // Un squelette.
          g
            ..oval(cx, 27, 9, 6, 0x20262E)
            ..oval(cx, 11, 8, 8, Ink.paper)
            ..rect(cx - 4, 17, 9, 5, Ink.paper);
          for (var i = -3; i < 5; i += 2) {
            g.rect(cx + i, 19, 1, 3, 0x3F4F5A);
          }
          g.rect(cx, 14, 2, 2, 0x3F4F5A);
      }
      // Ses yeux suivent la partie.
      final gaze = calm ? 0.0 : sin(now * 0.4) * 1.2;
      for (final k in const [-3, 3]) {
        if (blink) {
          g.rect(cx + k - 1, 11, 3, 1, 0x2A1F2C);
          continue;
        }
        g
          ..rect(cx + k - 1, 10, 3, 3, skeleton ? 0x2A1F2C : 0xFFFFFF)
          ..rect(cx + k + gaze, 10, 1.5, 2, skeleton ? 0xFF6A5A : 0x2A1F2C);
      }
    });
    g.image(canvas, x, y);
  }

  void _cat(Raster g, RoomActs acts, double now, {required bool calm}) {
    final x = plan.cat.x;
    final y = plan.cat.y + plan.cat.h;
    final e = now - acts.cat;
    final up = e < 2.6;
    final breath = calm ? 0.0 : sin(now * 1.8) * 0.6;
    const fur = 0xE08A3C;
    const dark = 0xB5602A;
    g.oval(x + 9, y - 4, 9, 4 + breath * 0.4, fur);
    for (var i = 0; i < 3; i++) {
      g.rect(x + 7 + i * 4, y - 8, 1, 4, dark);
    }
    final hx = x + 3;
    final hy = y - (up ? 10 : 5);
    if (up) g.limb(x + 5, y - 5, hx, hy, 3.4, 3, fur);
    g
      ..oval(hx, hy, 5, 4, fur)
      ..poly([hx - 5, hy - 1, hx - 4, hy - 7, hx - 1, hy - 3], fur)
      ..poly([hx + 1, hy - 3, hx + 4, hy - 7, hx + 5, hy - 1], fur);
    for (final k in const [-3, 1]) {
      up
          ? g.rect(hx + k, hy - 1, 2, 2, 0xD8F08A)
          : g.rect(hx + k, hy, 2, 1, 0x5A2A1A);
    }
    g
      ..rect(hx - 1, hy + 1, 2, 1, 0x5A2A1A)
      ..curve(
        (x + 16, y - 3),
        (x + 25, y - 2),
        (x + 23, y - 9 - (up && !calm ? sin(now * 6) * 4 : 0)),
        1.8,
        1.4,
        dark,
      );
    if (!up) return;
    const heart = 0xFF6F8A;
    for (var i = 0; i < 3; i++) {
      final v = (e * 0.6 + i / 3) % 1;
      final u = hx + 4 + i * 5 + sin(v * 6) * 2;
      final t = hy - 8 - v * 14;
      g
        ..rect(u - 2, t, 2, 2, heart)
        ..rect(u + 1, t, 2, 2, heart)
        ..rect(u - 2, t + 1, 5, 2, heart)
        ..rect(u - 1, t + 3, 3, 1, heart)
        ..rect(u, t + 4, 1, 1, heart);
    }
  }

  /// Chandelier : une bougie par niveau de blinds, qui fond avec le temps.
  void drawChandelier(
    Raster g,
    SceneState s,
    RoomActs acts,
    double now, {
    required bool calm,
  }) {
    final wind = _wind(acts, now);
    final fx = s.abduction;
    final e = now - acts.swing;
    final sway = calm
        ? 0.0
        : fx != null
        ? sin(now * 5) * 8 * sin(pi * fx.t)
        : sin(now * 0.7) * 1.2 +
              (e >= 0 && e < 5 ? sin(e * 5) * 9 * (1 - e / 5) : 0) +
              wind * sin(now * 4) * 3;
    const gold = 0xD9A441;
    const dark = 0x8A5A22;
    final x = px(plan.cx + sway);
    final y = chandelier.y + 22;
    for (var v = 0; v < y - 20; v += 4) {
      g.rect(mixNum(plan.cx, x, v / (y - 20)), v, v % 8 == 0 ? 2 : 1, 3, dark);
    }
    g
      ..oval(x, y - 19, 3, 3, gold)
      ..limb(x, y - 18, x, y + 6, 1.6, 1.6, gold)
      ..oval(x, y + 7, 4, 3.5, gold)
      ..oval(x, y + 11, 1.6, 2, dark);
    for (var a = 0.0; a < 2 * pi; a += 0.05) {
      g.rect(
        x + cos(a) * 34 - 1,
        y + sin(a) * 6,
        2,
        2,
        sin(a) > 0 ? gold : dark,
      );
    }
    for (final n in const [-1, 1]) {
      g
        ..curve(
          (x, y - 16),
          (x + n * 22, y - 12),
          (x + n * 33, y),
          1.2,
          1.2,
          gold,
        )
        ..curve(
          (x, y + 6),
          (x + n * 18, y + 12),
          (x + n * 33, y + 1),
          1.2,
          1.2,
          dark,
        );
    }
    // Au-delà de six niveaux, les bougies repartent pour un tour.
    final burn = s.burn % candles;
    final level = burn.floor();
    final part = burn - level;
    for (var i = 0; i < candles; i++) {
      final cx = x - 32 + i * 12.8;
      final cy = y + (i.isOdd ? 5 : -3) + (i == 0 || i == 5 ? 1 : 0);
      final left = i < level
          ? 0.0
          : i == level
          ? 1 - part
          : 1.0;
      final h = px(2 + left * 13);
      g
        ..rect(cx - 3, cy, 7, 2, gold)
        ..rect(cx - 2, cy + 2, 5, 1, dark)
        ..rect(cx - 1, cy - h, 4, h, i < level ? 0xC9B48F : Ink.paper)
        ..rect(cx + 2, cy - h, 1, h, 0xD8C398);
      if (i > level) {
        g.rect(cx, cy - h - 2, 1, 2, 0x3A2030);
        continue;
      }
      if (i < level) {
        g.rect(cx, cy - h - 1, 1, 1, 0x3A2030);
        if (i == level - 1 && part < 0.04 && !calm) {
          for (var j = 0; j < 5; j++) {
            final v = (now * 0.6 + j * 0.2) % 1;
            g.rect(
              cx + sin(v * 8 + j) * 3,
              cy - h - 3 - v * 16,
              2,
              2,
              0xB8B4BC,
            );
          }
        }
        continue;
      }
      final flicker = calm ? 0.0 : sin(now * 13) * 0.6 + sin(now * 21) * 0.4;
      final lean = calm ? 0.0 : wind * 4;
      final top = cy - h;
      g
        ..rect(
          cx - 2,
          top + 1,
          1,
          min(h - 1, 3 + (part * 6).floor()),
          Ink.paper,
        )
        ..withAlpha(0.16, () => g.oval(cx + 1, top - 4, 13, 12, 0xFFD97A))
        ..withAlpha(0.2, () => g.oval(cx + 1, top - 4, 7, 7, 0xFFD97A))
        ..rect(cx + 0.5, top - 2, 1, 2, 0x3A2030)
        ..poly([
          cx - 2, top - 2, cx + 1 + flicker + lean, top - 13 - flicker, //
          cx + 5, top - 3,
        ], 0xFF9A3C)
        ..oval(cx + 1, top - 4, 3.4, 3, 0xFF9A3C)
        ..oval(cx + 1 + flicker * 0.3, top - 4, 2, 3, 0xFFF3C4);
    }
  }

  /// Vent qui entre par la fenêtre ouverte.
  void drawWind(Raster g, RoomActs acts, double now, {required bool warm}) {
    final q = span(now, acts.window, acts.window + 3.2);
    if (q <= 0 || q >= 1) return;
    final l = plan.window;
    for (var i = 0; i < 70; i++) {
      final v = (now * (0.5 + i % 4 * 0.12) + i * 0.137) % 1;
      if (sin(pi * q) <= v * 0.4) continue;
      final size = i % 3 == 0 ? 2 : 1;
      g.rect(
        l.x +
            l.w / 2 +
            (i.isOdd ? 1 : -1) * v * plan.width * 0.6 * (i * 13 % 10 / 10 + .2),
        l.y + l.h * 0.5 + v * plan.height * 0.5 + sin(v * 9 + i) * 8,
        size,
        size,
        warm ? 0xF8D07A : 0xF4F7FF,
      );
    }
  }

  /// Étincelles sur les objets encore jamais touchés.
  void drawHints(
    Raster g,
    RoomActs acts,
    double now, {
    required bool seated,
    required bool calm,
  }) {
    for (final t in targets(acts, seated: seated)) {
      if (acts.tried.contains(t.object) || (t.bottle ?? 2) != 2) continue;
      final v = calm ? 1.0 : (sin(now * 3 + t.box.x) + 1) / 2;
      if (v <= 0.35) continue;
      final x = t.box.x + t.box.w - 1;
      final y = t.box.y + 1;
      g
        ..rect(x - 3 * v, y, 6 * v + 1, 1, 0xFFF3C4)
        ..rect(x, y - 3 * v, 1, 6 * v + 1, 0xFFF3C4);
    }
  }
}
