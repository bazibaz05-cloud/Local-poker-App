import 'dart:math';

import 'raster.dart';
import 'scene_state.dart';

/// Paysage caché derrière le mur, un par créature.
Raster paintUniverse(RoomPlan plan, Creature k) {
  final w = plan.width;
  final h = plan.height;
  final b = plan.wallBase;
  final g = Raster(w, h);
  void sky(int top, int low) {
    const n = 7;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x += 2) {
        final v = (y / b * n + (((x >> 1) + y).isOdd ? 0.5 : 0)).floor() / n;
        g.rect(x, y, 2, 1, blend(top, low, clip(v)));
      }
    }
  }

  void hill(double at, num height, double f, num phase, int color) {
    for (var x = 0; x < w; x++) {
      final v =
          b * at +
          sin(x * f + phase) * height +
          sin(x * f * 2.7 + phase) * height * 0.35;
      g.rect(x, v, 1, h - v, color);
    }
  }

  switch (k) {
    case Creature.kraken:
      sky(0x3AA0BB, 0x0B2146);
      g.withAlpha(0.12, () {
        for (var i = 0; i < 6; i++) {
          g.poly([
            w * (0.1 + i * 0.17), 0, w * (0.15 + i * 0.17), 0, //
            w * (0.02 + i * 0.2), b, w * (-0.08 + i * 0.2), b,
          ], 0xD8FBFF);
        }
      });
      hill(0.72, 5, 0.03, 1, 0x123A5C);
      // Épave.
      final x = w * 0.5;
      final y = b * 0.62;
      const wood = 0x1C2F46;
      g
        ..poly([
          x - 46, y - 6, x + 40, y - 16, x + 30, y + 16, x - 32, y + 22, //
        ], wood)
        ..limb(x - 14, y, x - 22, y - 46, 1.6, 1.2, wood)
        ..limb(x + 14, y - 6, x + 10, y - 40, 1.6, 1, wood)
        ..poly([x - 22, y - 44, x + 2, y - 34, x - 18, y - 16], 0x27425C);
      for (var i = 0; i < 4; i++) {
        g.oval(x - 24 + i * 16, y + 4 - i * 3, 2.5, 2.5, 0xF2C14E);
      }
      hill(0.86, 4, 0.05, 3, 0xD9B77A);
      for (var i = 0; i < w / 9; i++) {
        for (var v = 0; v < 16 + (i * 13) % 26; v++) {
          g.rect(
            i * 9 + 3 + sin(v * 0.3 + i) * 2,
            b * 0.9 - v,
            2,
            1,
            i.isOdd ? 0x2F8A6A : 0xC4533F,
          );
        }
      }
    case Creature.flower:
      sky(0x5A1226, 0x1A0716);
      g
        ..oval(w * 0.72, b * 0.22, b * 0.13, b * 0.13, 0xC8414F)
        ..oval(w * 0.74, b * 0.2, b * 0.1, b * 0.1, 0xE5735A);
      hill(0.6, 8, 0.04, 2, 0x3A0D1E);
      const dark = 0x14060F;
      for (var i = 0; i < w / 22; i++) {
        final x = i * 22 + (i * 7) % 11;
        final v = b * (0.35 + (i * 37) % 30 / 100);
        g.limb(x, b, x + 4, b - v, 3.5, 1, dark);
        for (var j = 0; j < 5; j++) {
          g.limb(
            x + 3,
            b - v * (0.4 + j * 0.13),
            x + (j.isOdd ? 1 : -1) * (9 + j * 2),
            b - v * (0.52 + j * 0.13),
            1.4,
            0.7,
            dark,
          );
        }
      }
      hill(0.88, 3, 0.06, 0, dark);
    case Creature.saucer:
      sky(0x0B0D28, 0x3B2F78);
      for (var i = 0; i < w / 2.2; i++) {
        final size = i % 9 == 0 ? 2 : 1;
        g.rect(
          (i * 97 + i * i * 3) % w,
          (i * 61 + i * i) % b,
          size,
          size,
          i % 3 == 0 ? 0x9FD8FF : 0xFFF6E2,
        );
      }
      final x = w * 0.22;
      final y = b * 0.3;
      final r = b * 0.13;
      g
        ..oval(x, y, r, r, 0xC4533F)
        ..oval(x - r * 0.15, y - r * 0.15, r * 0.82, r * 0.82, 0xE58A5A);
      for (var i = -3; i < 3; i++) {
        g.rect(x - r * 0.8, y + i * r * 0.25, r * 1.5, 2, 0xC4533F);
      }
      // Anneau, caché derrière la planète.
      for (var a = 0.0; a < 2 * pi; a += 0.03) {
        final u = x + cos(a) * r * 1.8;
        if (sin(a) > -0.1 || (u - x).abs() > r) {
          g.rect(u, y + sin(a) * r * 0.45 + cos(a) * r * 0.3, 2, 2, 0xFFE2A0);
        }
      }
      g
        ..oval(w * 0.8, b * 0.2, b * 0.06, b * 0.06, 0x9FD8FF)
        ..oval(w * 0.81, b * 0.19, b * 0.04, b * 0.04, 0xD8F2FF);
      hill(0.8, 3, 0.03, 1, 0x8B8FA8);
      hill(0.84, 3, 0.05, 4, 0xA9ADC2);
      for (var i = 0; i < 9; i++) {
        g.oval(
          (i * 53 + 20) % w,
          b * (0.88 + (i % 3) * 0.04),
          9 - i % 4 * 2,
          2.5,
          0x74789A,
        );
      }
    case Creature.worm:
      sky(0xE8794A, 0xFFD79A);
      g
        ..oval(w * 0.3, b * 0.24, b * 0.1, b * 0.1, 0xFFF3C4)
        ..oval(w * 0.45, b * 0.33, b * 0.05, b * 0.05, 0xFFF3C4);
      hill(0.52, 10, 0.02, 1, 0xD98A55);
      hill(0.64, 9, 0.028, 4, 0xC4703F);
      for (var i = 0; i < 3; i++) {
        final x = w * (0.62 + i * 0.13);
        g.poly([
          x, b * 0.63, x + 4, b * (0.38 + i * 0.05), x + 12, b * 0.63, //
        ], 0x8A4A30);
      }
      hill(0.78, 7, 0.035, 2, 0xE6A35E);
      for (var i = 0; i < w * 1.2; i++) {
        g.rect((i * 41) % w, b * (0.82 + (i * 17) % 30 / 100), 3, 1, 0xC8803F);
      }
    case Creature.rex:
      sky(0xF2A65A, 0x4F9A78);
      // Volcan.
      final x = w * 0.5;
      g
        ..poly([
          x - w * 0.2, b * 0.72, x - 10, b * 0.24, x + 12, b * 0.24, //
          x + w * 0.2, b * 0.72,
        ], 0x4A3A48)
        ..poly([
          x - 10, b * 0.24, x + 12, b * 0.24, x + 6, b * 0.36, //
          x + 1, b * 0.3, x - 5, b * 0.4,
        ], 0xFF6A3C);
      for (var i = 0; i < 5; i++) {
        g.oval(x + i * 9, b * (0.2 - i * 0.03), 7 + i * 2, 5 + i, 0x7A6A78);
      }
      hill(0.62, 8, 0.04, 2, 0x2F7A4D);
      hill(0.76, 6, 0.06, 5, 0x1F5A3C);
      for (var i = 0; i < w / 34 + 1; i++) {
        final u = i * 34 + 6;
        final t = b * (0.42 + (i % 3) * 0.08);
        g.limb(u, b, u + 5, t, 3, 2, 0x3A2A28);
        for (var j = 0; j < 7; j++) {
          final a = j * 0.9;
          g.curve(
            (u + 5, t),
            (u + 5 + cos(a) * 12, t - 9),
            (u + 5 + cos(a) * 21, t + 7 + sin(a) * 5),
            2.4,
            0.8,
            j.isOdd ? 0x2F8A4A : 0x246B3C,
          );
        }
      }
      hill(0.9, 3, 0.09, 1, 0x174A30);
  }
  return g;
}

/// Poussières, bulles et étoiles qui bougent dans l'univers.
void drawUniverseLife(Raster g, RoomPlan plan, Creature k, double now) {
  final w = plan.width;
  final b = plan.wallBase;
  final speed = switch (k) {
    Creature.kraken => -16,
    Creature.saucer || Creature.worm => 0,
    _ => 9,
  };
  for (var i = 0; i < 26; i++) {
    final x = (i * 67 + 13) % w;
    final y = (i * 29 + now * speed * (1 + i % 3 * 0.5)) % b;
    switch (k) {
      case Creature.worm:
        g.rect(
          (x + now * 60 * (1 + i % 3)) % w,
          b * (0.5 + (i % 9) * 0.05),
          5,
          1,
          0xFFE2A0,
        );
      case Creature.saucer:
        if ((now * 3 + i).floor() % 5 == 0) g.rect(x, y, 2, 2, 0xFFFFFF);
      case Creature.kraken:
        g.oval(x, y, 1.6, 1.6, 0xC8F4F8);
      case Creature.flower || Creature.rex:
        g.rect(
          x + sin(now + i) * 5,
          y,
          2,
          2,
          k == Creature.flower ? 0xFF8A7A : 0xF8D07A,
        );
    }
  }
  final beat = now * 2.3;
  if (k == Creature.flower && beat.floor() % 7 == 0 && beat % 1 < 0.25) {
    g.withAlpha(0.3, () => g.rect(0, 0, w, plan.height, 0xFF9A8A));
  }
}

/// Chute du mur : 0 debout, 1 à plat, puis relevé par des cordes.
double wallFall(double t) => t < 0.24
    ? pow(span(t, 0.13, 0.24), 2.4).toDouble()
    : 1 - ease(span(t, 0.87, 0.97));

/// Dessine le mur [wall] qui bascule vers la table, et l'univers derrière.
void drawFallingWall(
  Raster g,
  RoomPlan plan,
  Raster wall,
  Raster universe,
  Creature k,
  double t,
  double now,
) {
  final w = plan.width;
  final b = plan.wallBase;
  final angle = wallFall(t) * pi / 2;
  final h = px(b * cos(angle));
  final s = sin(angle);
  g.copy(universe);
  drawUniverseLife(g, plan, k, now);
  for (var y = 0; y < h; y++) {
    final v = y / h;
    final rowW = px(w * mixNum(1 - 0.34 * s, 1, v));
    g.image(
      wall,
      px((w - rowW) / 2),
      b - h + y,
      w: rowW,
      h: 1,
      from: (0, (v * b).floor(), w, 1),
    );
  }
  if (h > 1) {
    final top = w * (1 - 0.34 * s);
    g
      ..withAlpha(
        0.55 * s,
        () => g.poly([
          (w - top) / 2, b - h, (w + top) / 2, b - h, w, b, 0, b, //
        ], 0x140C1C),
      )
      ..rect((w - top) / 2, b - h - 3, top, 3, 0xE0B27A)
      ..rect((w - top) / 2, b - h - 1, top, 1, 0x8A5A3C);
    for (final n in const [-1, 1]) {
      final x = w / 2 + n * top * 0.42;
      final (ex, ey) = t > 0.5 ? (x, 0) : (x + n * 8, b - h - 18);
      g.limb(x, b - h - 2, ex, ey, 0.7, 0.7, 0xE8D5A8);
    }
  } else {
    g.rect(0, b - 2, w, 2, 0x8A5A3C);
  }
  // Poussière à l'impact.
  final d = span(t, 0.235, 0.36);
  if (d > 0 && d < 1) {
    g.withAlpha(1 - d, () {
      for (var i = 0; i < 46; i++) {
        final x = i * w / 46 + (i * 7) % 5;
        final r = (2 + (i * 5) % 5) * (1 - d * 0.7);
        g.oval(
          x + sin(i) * d * 12,
          plan.edge(clip(x, 6, w - 6)) - 3 - d * (10 + (i * 11) % 26),
          r + 2,
          r,
          i.isOdd ? 0xD8C3A0 : 0xB89A78,
        );
      }
    });
  }
  // Le chat se cache derrière la table.
  final cat = span(t, 0.27, 0.31) * (1 - span(t, 0.84, 0.88));
  if (cat > 0) {
    final x = plan.cx;
    final y = plan.top + 7 - cat * 9;
    const fur = 0xE08A3C;
    g
      ..poly([x - 7, y + 4, x - 6, y - 5, x - 1, y], fur)
      ..poly([x + 1, y, x + 6, y - 5, x + 7, y + 4], fur)
      ..oval(x, y + 4, 8, 5, fur)
      ..oval(x - 3, y + 2, 1.6, 2, 0xD8F08A)
      ..oval(x + 4, y + 2, 1.6, 2, 0xD8F08A);
  }
}

/// Neige derrière la vitre.
void drawSnow(Raster g, RoomPlan plan, double now) {
  final l = plan.window;
  for (var i = 0; i < 34; i++) {
    final size = i % 4 == 3 ? 2 : 1;
    g.rect(
      l.x + (i * 37 + sin(now * 0.8 + i) * 4) % l.w,
      l.y + (i * 23 + now * (5 + i % 4 * 2.2)) % l.h,
      size,
      size,
      0xF4F7FF,
    );
  }
}

/// Bruine lumineuse au-dessus de la table.
void drawMotes(Raster g, RoomPlan plan, double now) {
  for (var i = 0; i < 14; i++) {
    g.rect(
      plan.cx + sin(i * 2.4 + now * 0.2) * 60,
      (i * 41 + 260 - now * (3 + i % 3)) % plan.top,
      1,
      1,
      0xFFE9B5,
    );
  }
}
