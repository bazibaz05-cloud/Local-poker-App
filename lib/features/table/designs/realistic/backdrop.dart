import 'dart:math';

import 'raster.dart';
import 'scene_state.dart';

/// Bouteille de l'étagère.
typedef Bottle = ({int x, int y, int w, int h, int color});

/// Décor fixe : mur, fenêtre, bouteilles et table, éclairés une fois pour
/// toutes.
final class Backdrop {
  /// Dessine le décor.
  factory Backdrop(RoomPlan plan, RoomLook look) {
    final wall = Raster(plan.width, plan.height);
    final bottles = <Bottle>[];
    _paintWall(wall, plan, look.mood, bottles);
    _light(wall, plan, look.mood);
    _paintSky(wall, plan, look.mood);
    final shelf = Raster(plan.width, plan.height);
    for (final b in bottles) {
      shelf
        ..rect(b.x, b.y + 4, b.w, b.h - 4, b.color)
        ..rect(b.x + b.w ~/ 2 - 1, b.y, 2, 4, darker(b.color, 0.2))
        ..rect(b.x, b.y + 4, 1, b.h - 4, lighter(b.color, 0.4))
        ..rect(b.x, b.y + 4 + ((b.h - 4) * 0.4).floor(), b.w, 3, Ink.paper);
    }
    _light(shelf, plan, look.mood);
    final table = Raster(plan.width, plan.height);
    _paintTable(table, plan, feltColors[look.felt]);
    _light(table, plan, look.mood, table: true);
    return Backdrop._(wall, shelf, table, bottles);
  }

  Backdrop._(this.wall, this.shelf, this.table, this.bottles);

  /// Mur et fenêtre.
  final Raster wall;

  /// Bouteilles seules.
  final Raster shelf;

  /// Table seule.
  final Raster table;

  /// Bouteilles, pour les faire tomber.
  final List<Bottle> bottles;

  /// Trame de Bayer.
  static const bayer = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];

  /// Seuil de la trame au pixel ([x], [y]), de 0 à 1.
  static double dither(int x, int y) =>
      (bayer[(y & 3) * 4 + (x & 3)] + 0.5) / 16;

  static void _paintWall(
    Raster g,
    RoomPlan p,
    Mood mood,
    List<Bottle> bottles,
  ) {
    final w = p.width;
    final h = p.height;
    final wall = mood.wall;
    g.rect(0, 0, w, h, wall);
    for (var x = (w ~/ 2) % 16; x < w; x += 16) {
      g.rect(x, 0, 1, h, darker(wall, 0.12));
      for (var y = (x ~/ 16) % 2 * 12 + 6; y < p.top; y += 24) {
        g.poly([
          x + 8,
          y - 4,
          x + 11,
          y,
          x + 8,
          y + 4,
          x + 5,
          y,
        ], lighter(wall, 0.1));
      }
    }
    // Lambris.
    final base = p.top - 26;
    g
      ..rect(0, base, w, h, 0x70402C)
      ..rect(0, base, w, 2, 0xA4643F)
      ..rect(0, base + 2, w, 1, 0x4A2822);
    for (var x = (w ~/ 2) % 30; x < w; x += 30) {
      g
        ..rect(x, base + 3, 1, 60, 0x4A2822)
        ..rect(x + 4, base + 8, 22, 50, 0x643726)
        ..rect(x + 4, base + 8, 22, 1, 0x4A2822);
    }
    const colors = [
      0xC4533F, 0xD8A24A, 0x3F8F86, 0xE8D5A8, 0x7A4F86, 0x4F8A4A, //
    ];
    void fill(int from, int to, int shelfY, int k) {
      for (var i = 0, x = from; x < to; i++) {
        final height = 10 + (i * 7 + k * 5) % 9;
        final width = 5 + (i + k) % 3;
        bottles.add((
          x: x,
          y: shelfY - height - 4,
          w: width,
          h: height + 4,
          color: colors[(i * 5 + k) % 6],
        ));
        x += width + 3;
      }
    }

    void shelf(int x, int y, int width) => g
      ..rect(x, y, width, 3, 0x8A5135)
      ..rect(x, y, width, 1, 0xC08050)
      ..rect(x, y + 3, width, 1, darker(wall, 0.4))
      ..rect(x + 4, y + 3, 2, 4, 0x5A3023)
      ..rect(x + width - 6, y + 3, 2, 4, 0x5A3023);

    final s = p.shelf;
    if (!p.portrait) {
      final width = max(24, s.w - 78);
      fill(85, 82 + width - 8, s.y, 1);
      shelf(82, s.y, width);
    }
    shelf(s.x, s.y, s.w);
    fill(s.x + 31, w - 13, s.y, 3);
    final l = p.window;
    g
      ..rect(l.x - 5, l.y - 5, l.w + 10, l.h + 10, 0x5A3023)
      ..rect(l.x - 4, l.y - 4, l.w + 8, l.h + 8, 0xA4643F)
      ..rect(l.x - 1, l.y - 1, l.w + 2, l.h + 2, 0x5A3023);
  }

  static void _paintSky(Raster g, RoomPlan p, Mood mood) {
    final l = p.window;
    for (var y = 0; y < l.h; y++) {
      for (var x = 0; x < l.w; x++) {
        final v = (y / l.h * 5 + dither(x, y)).floor() / 5;
        g.rect(
          l.x + x,
          l.y + y,
          1,
          1,
          blend(mood.skyTop, mood.skyLow, clip(v)),
        );
      }
    }
    void hill(num phase, num height, double f, int color) {
      for (var x = 0; x < l.w; x++) {
        final v = px(
          height + sin(x * f + phase) * 4 + sin(x * f * 2.3 + phase) * 2,
        );
        g.rect(l.x + x, l.y + l.h - v, 1, v, color);
      }
    }

    if (mood == Mood.day) {
      g.oval(l.x + l.w - 16, l.y + 14, 8, 8, 0xFFF3C4);
    } else {
      g
        ..oval(l.x + l.w - 15, l.y + 12, 6, 6, Ink.paper)
        ..oval(
          l.x + l.w - 12,
          l.y + 10,
          5,
          5,
          blend(mood.skyTop, mood.skyLow, 0.2),
        );
    }
    final snow = mood == Mood.winter;
    hill(1, 20, 0.09, blend(mood.skyLow, snow ? 0xC9D6EA : 0x4F8A6A, 0.35));
    hill(
      3,
      12,
      0.13,
      snow
          ? 0xC9D6EA
          : mood == Mood.day
          ? 0x5F9A62
          : 0x2A3158,
    );
    for (final (x, h) in const [(8, 20), (17, 14), (54, 17), (64, 23)]) {
      for (var i = 0; i < 3; i++) {
        g.poly([
          l.x + x, l.y + l.h - h + i * 4 - 2, //
          l.x + x + 4 + i, l.y + l.h - h + i * 5 + 6,
          l.x + x - 4 - i, l.y + l.h - h + i * 5 + 6,
        ], snow && i == 0 ? 0xEEF3FA : 0x254A4E);
      }
    }
  }

  static void _paintTable(Raster g, RoomPlan p, int felt) {
    final cx = p.cx;
    final cy = p.cy;
    final rx = p.rx;
    final ry = p.ry;
    g
      ..oval(cx, cy + 5, rx, ry, 0x3A1D1C)
      ..oval(cx, cy, rx, ry, 0x7C452D)
      ..oval(cx, cy + 1, rx - 2, ry - 1, 0xA5633F)
      ..oval(cx, cy + 4, rx - 4, ry - 3, 0x6A3828)
      ..oval(cx, cy + 11, rx - 9, ry - 9, darker(felt, 0.45))
      ..oval(cx, cy + 14, rx - 10, ry - 10, felt)
      ..oval(cx, cy + 24, rx - 28, ry - 19, lighter(felt, 0.28))
      ..oval(cx, cy + 25, rx - 29.5, ry - 20, felt);
    final w = p.width;
    final h = p.height;
    final grain = darker(felt, 0.12);
    for (var i = 0; i < w * h / 70; i++) {
      final x = (i * 73 + (i * i) % 31) % w;
      final y = (i * 131 + (i * i) % 57) % h;
      if (y > p.edge(clip(x, 8, w - 8)) + 16) g.rect(x, y, 1, 1, grain);
    }
  }

  /// Lumière du chandelier, en paliers tramés.
  static void _light(Raster g, RoomPlan p, Mood mood, {bool table = false}) {
    final w = p.width;
    final h = p.height;
    final lx = w / 2;
    final ly = table ? p.boardY + 10 : p.top * 0.35;
    final rx = table ? w * (p.portrait ? 0.75 : 0.52) : w * 0.6;
    final ry = table ? h * (p.portrait ? 0.36 : 0.52) : h * 0.5;
    final tint = [
      for (final s in [16, 8, 0]) (mood.tint >> s & 0xFF) * 0.55,
    ];
    const warm = [255, 232, 180];
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = y * w + x;
        final c = g.pixels[i];
        if (c >>> 24 == 0) continue;
        var v = 1 - sqrt(pow((x - lx) / rx, 2) + pow((y - ly) / ry, 2));
        v = clip(mood.ambient + v * (1.15 - mood.ambient) * 0.95, 0.2, 1.12);
        v = (v * 9 + dither(x, y)).floor() / 9;
        var out = c & 0xFF000000;
        for (var j = 0; j < 3; j++) {
          final a = c >> (8 * j) & 0xFF;
          final lit = v <= 1
              ? mixNum(tint[j], a, v)
              : mixNum(a, warm[j], (v - 1) * 1.3);
          out |= lit.round().clamp(0, 255) << (8 * j);
        }
        g.pixels[i] = out;
      }
    }
  }
}
