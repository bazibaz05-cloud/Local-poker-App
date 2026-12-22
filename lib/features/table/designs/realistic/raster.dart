import 'dart:math';
import 'dart:typed_data';

/// Sinus en raccourci, pour les dessins.
double wave(num x) => sin(x);

/// Arrondi de la maquette : au plus proche, la moitié vers le haut.
int px(num v) => (v + 0.5).floor();

/// Borne [v] entre [a] et [b].
double clip(num v, [num a = 0, num b = 1]) =>
    (v < a
            ? a
            : v > b
            ? b
            : v)
        .toDouble();

/// Interpolation de [a] à [b].
double mixNum(num a, num b, num t) => a + (b - a) * t.toDouble();

/// Avancement de [q] entre [a] et [b], de 0 à 1.
double span(num q, num a, num b) => clip((q - a) / (b - a));

/// Départ et arrivée en douceur.
double ease(num t) =>
    t < 0.5 ? 4.0 * t * t * t : 1 - pow(-2 * t + 2, 3).toDouble() / 2;

/// Arrivée en douceur.
double easeOut(num t) => 1 - pow(1 - t, 3).toDouble();

/// Mélange deux couleurs `0xRRGGBB`.
int blend(int a, int b, num t) {
  int channel(int shift) =>
      px(mixNum((a >> shift) & 0xFF, (b >> shift) & 0xFF, t)) << shift;
  return channel(16) | channel(8) | channel(0);
}

/// Couleur assombrie, vers un bleu nuit.
int darker(int c, [num t = 0.3]) => blend(c, 0x14162E, t);

/// Couleur éclaircie, vers une lumière chaude.
int lighter(int c, [num t = 0.25]) => blend(c, 0xFFF0C8, t);

/// Couleurs partagées.
abstract final class Ink {
  /// Papier des cartes et des bulles.
  static const paper = 0xFDF3DC;

  /// Encre noire.
  static const black = 0x272A3F;

  /// Encre rouge.
  static const red = 0xCF3340;

  /// Bandeaux sombres.
  static const night = 0x141C2E;

  /// Doré.
  static const gold = 0xFFD25E;
}

/// Image de pixels et ses primitives, sans anticrénelage.
///
/// Les pixels sont rangés pour `PixelFormat.rgba8888`. Les couleurs données
/// aux méthodes s'écrivent `0xRRGGBB` ; [alpha] règle la transparence des
/// traits suivants.
final class Raster {
  /// Crée une image transparente.
  Raster(this.width, this.height) : pixels = Uint32List(width * height);

  /// Dessine une petite image.
  factory Raster.draw(int width, int height, void Function(Raster g) paint) {
    final r = Raster(max(1, width), max(1, height));
    paint(r);
    return r;
  }

  /// Largeur.
  final int width;

  /// Hauteur.
  final int height;

  /// Pixels, ligne par ligne.
  final Uint32List pixels;

  /// Opacité des prochains dessins (0 à 1).
  double alpha = 1;

  /// Efface tout.
  void clear() => pixels.fillRange(0, pixels.length, 0);

  /// Exécute [paint] avec l'opacité [a].
  void withAlpha(double a, void Function() paint) {
    final before = alpha;
    alpha = a;
    paint();
    alpha = before;
  }

  static int _pack(int c) =>
      0xFF000000 | ((c & 0xFF) << 16) | (c & 0xFF00) | ((c >> 16) & 0xFF);

  /// Pose la couleur rangée [src] sur le pixel [i], à l'opacité [a]/256.
  void _over(int i, int src, int a) {
    if (a >= 256) {
      pixels[i] = src;
      return;
    }
    final dst = pixels[i];
    final da = dst >>> 24;
    if (da == 0) {
      pixels[i] = (min(255, a) << 24) | (src & 0xFFFFFF);
      return;
    }
    final b = 256 - a;
    final rb = (((src & 0xFF00FF) * a + (dst & 0xFF00FF) * b) >> 8) & 0xFF00FF;
    final g = (((src & 0xFF00) * a + (dst & 0xFF00) * b) >> 8) & 0xFF00;
    final out = min(255, da + (((255 - da) * a) >> 8));
    pixels[i] = (out << 24) | rb | g;
  }

  void _span(int y, int x0, int x1, int packed, int a) {
    if (y < 0 || y >= height) return;
    final from = y * width + (x0 < 0 ? 0 : x0);
    final to = y * width + (x1 > width ? width : x1);
    if (from >= to) return;
    if (a >= 256) {
      pixels.fillRange(from, to, packed);
    } else {
      for (var i = from; i < to; i++) {
        _over(i, packed, a);
      }
    }
  }

  int get _alpha => (alpha * 256).round();

  /// Rectangle plein.
  void rect(num x, num y, num w, num h, int color) {
    final x0 = px(x);
    final y0 = px(y);
    final x1 = x0 + px(w);
    final packed = _pack(color);
    final a = _alpha;
    for (var j = max(0, y0); j < min(height, y0 + px(h)); j++) {
      _span(j, x0, x1, packed, a);
    }
  }

  /// Ellipse pleine de centre ([cx], [cy]).
  void oval(num cx, num cy, num rx, num ry, int color) {
    final x = px(cx);
    final y = px(cy);
    final packed = _pack(color);
    final a = _alpha;
    final n = ry.ceil();
    for (var j = -n; j < n; j++) {
      final k = (j + 0.5) / ry;
      final q = 1 - k * k;
      if (q <= 0) continue;
      final w = px(rx * sqrt(q));
      if (w > 0) _span(y + j, x - w, x + w, packed, a);
    }
  }

  /// Polygone plein ; [points] : x, y, x, y…
  void poly(List<num> points, int color) {
    final n = points.length ~/ 2;
    var top = double.infinity;
    var bottom = double.negativeInfinity;
    for (var i = 0; i < n; i++) {
      top = min(top, points[2 * i + 1].toDouble());
      bottom = max(bottom, points[2 * i + 1].toDouble());
    }
    final packed = _pack(color);
    final a = _alpha;
    final xs = <double>[];
    for (var y = max(0, top.floor()); y < min(height, bottom.ceil()); y++) {
      xs.clear();
      final m = y + 0.5;
      for (var i = 0; i < n; i++) {
        final j = (i + 1) % n;
        final x0 = points[2 * i];
        final y0 = points[2 * i + 1];
        final x1 = points[2 * j];
        final y1 = points[2 * j + 1];
        if ((y0 <= m) != (y1 <= m)) {
          xs.add(x0 + (m - y0) * (x1 - x0) / (y1 - y0));
        }
      }
      xs.sort();
      for (var i = 0; i + 1 < xs.length; i += 2) {
        _span(y, px(xs[i]), px(xs[i + 1]), packed, a);
      }
    }
  }

  /// Trait épais (bras, doigts), de rayon [r0] à [r1].
  void limb(num x0, num y0, num x1, num y1, num r0, num r1, int color) {
    final length = sqrt(pow(x1 - x0, 2) + pow(y1 - y0, 2));
    final n = (length / (max(r0, r1) < 1 ? 0.8 : 1.5)).ceil() + 1;
    for (var i = 0; i <= n; i++) {
      final t = i / n;
      final r = mixNum(r0, r1, t);
      final x = mixNum(x0, x1, t);
      final y = mixNum(y0, y1, t);
      r < 1 ? rect(x, y, 1, 1, color) : oval(x, y, r, r, color);
    }
  }

  /// Courbe épaisse de [a] à [c], tirée vers [b], dessinée jusqu'à [to] ;
  /// [dots] : couleur des ventouses, avec un reflet le long de la courbe.
  void curve(
    (num, num) a,
    (num, num) b,
    (num, num) c,
    num r0,
    num r1,
    int color, {
    double to = 1,
    int? dots,
  }) {
    const n = 26;
    for (var i = 0; i <= n * to; i++) {
      final t = i / n;
      final u = 1 - t;
      final x = u * u * a.$1 + 2 * t * u * b.$1 + t * t * c.$1;
      final y = u * u * a.$2 + 2 * t * u * b.$2 + t * t * c.$2;
      final r = mixNum(r0, r1, t);
      oval(x, y, r, r, color);
      if (dots == null) continue;
      oval(x - r * 0.3, y - r * 0.35, r * 0.55, r * 0.5, lighter(color));
      if (i % 3 == 0) {
        final d = max(1, r * 0.32);
        oval(x + r * 0.35, y + r * 0.3, d, d, dots);
      }
    }
  }

  /// Motif plein ou vide.
  void mask(List<List<bool>> m, num x, num y, int color) {
    final x0 = px(x);
    final y0 = px(y);
    for (final (j, row) in m.indexed) {
      for (final (i, on) in row.indexed) {
        if (on) rect(x0 + i, y0 + j, 1, 1, color);
      }
    }
  }

  /// Copie [src] en ([x], [y]), étirée à [w] × [h] ; [from] : zone de [src]
  /// (x, y, largeur, hauteur).
  void image(
    Raster src,
    num x,
    num y, {
    num? w,
    num? h,
    (int, int, int, int)? from,
  }) {
    final (sx, sy, sw, sh) = from ?? (0, 0, src.width, src.height);
    final x0 = px(x);
    final y0 = px(y);
    final dw = px(w ?? sw);
    final dh = px(h ?? sh);
    if (dw <= 0 || dh <= 0 || sw <= 0 || sh <= 0) return;
    final a = _alpha;
    for (var j = max(0, -y0); j < min(dh, height - y0); j++) {
      final v = sy + (dh == sh ? j : ((j + 0.5) * sh / dh).floor());
      if (v < 0 || v >= src.height) continue;
      final row = v * src.width;
      final out = (y0 + j) * width + x0;
      for (var i = max(0, -x0); i < min(dw, width - x0); i++) {
        final u = sx + (dw == sw ? i : ((i + 0.5) * sw / dw).floor());
        if (u < 0 || u >= src.width) continue;
        final c = src.pixels[row + u];
        final ca = c >>> 24;
        if (ca == 0) continue;
        _over(out + i, c | 0xFF000000, ca == 255 ? a : (ca * a) >> 8);
      }
    }
  }

  /// Copie tous les pixels d'une image de même taille.
  void copy(Raster src) => pixels.setAll(0, src.pixels);

  /// Teinte toute l'image vers la nuance [hue] (0 à 360), en gardant les
  /// ombres et les lumières.
  void tint(double hue, double strength) {
    // Couleur vive de cette nuance, de luminance moyenne.
    double wheel(double shift) {
      final k = (hue / 60 + shift) % 6;
      return clip(min(k, 4 - k)).toDouble();
    }

    final r = 0.35 + 1.3 * wheel(2);
    final g = 0.35 + 1.3 * wheel(0);
    final b = 0.35 + 1.3 * wheel(4);
    final a = (strength * 256).round();
    final keep = 256 - a;
    for (var i = 0; i < pixels.length; i++) {
      final c = pixels[i];
      final cr = c & 0xFF;
      final cg = c >> 8 & 0xFF;
      final cb = c >> 16 & 0xFF;
      final light = (cr * 77 + cg * 151 + cb * 28) >> 8;
      final nr = (cr * keep + min(255, light * r).toInt() * a) >> 8;
      final ng = (cg * keep + min(255, light * g).toInt() * a) >> 8;
      final nb = (cb * keep + min(255, light * b).toInt() * a) >> 8;
      pixels[i] = 0xFF000000 | nb << 16 | ng << 8 | nr;
    }
  }

  /// Fait onduler l'image : chaque ligne est décalée de [offset] pixels, et
  /// ses bords sont prolongés.
  void ripple(double Function(int y) offset) {
    final row = Uint32List(width);
    for (var y = 0; y < height; y++) {
      final d = offset(y).round();
      if (d == 0) continue;
      final start = y * width;
      row.setRange(0, width, pixels, start);
      for (var x = 0; x < width; x++) {
        final from = x - d;
        pixels[start + x] =
            row[from < 0
                ? 0
                : from >= width
                ? width - 1
                : from];
      }
    }
  }

  /// Texte en capitales, police 5 × 7.
  void text(String s, num x, num y, int color) {
    var left = px(x);
    final top = px(y);
    for (final ch in s.split('')) {
      final accent = _accents[ch];
      final glyph = _glyph(accent?.$1 ?? ch);
      for (final (i, bits) in glyph.indexed) {
        for (var j = 0; j < 7; j++) {
          if (bits >> j & 1 == 1) rect(left + i, top + j, 1, 1, color);
        }
      }
      if (accent case (_, final side)?) {
        rect(left + 2, top - 2, 1, 1, color);
        rect(left + 2 + side, top - (side == 0 ? 2 : 3), 1, 1, color);
      }
      left += glyph.length + 1;
    }
  }
}

const _font = {
  '0': '3E5149453E', '1': '00427F4000', '2': '4261514946', //
  '3': '2141454B31', '4': '1814127F10', '5': '2745454539',
  '6': '3C4A494930', '7': '0171090503', '8': '3649494936',
  '9': '064949291E', 'A': '7E1111117E', 'B': '7F49494936',
  'C': '3E41414122', 'D': '7F4141221C', 'E': '7F49494941',
  'F': '7F09090901', 'G': '3E4149497A', 'H': '7F0808087F',
  'I': '00417F4100', 'J': '2040413F01', 'K': '7F08142241',
  'L': '7F40404040', 'M': '7F020C027F', 'N': '7F0408107F',
  'O': '3E4141413E', 'P': '7F09090906', 'Q': '3E4151215E',
  'R': '7F09192946', 'S': '4649494931', 'T': '01017F0101',
  'U': '3F4040403F', 'V': '1F2040201F', 'W': '3F4038403F',
  'X': '6314081463', 'Y': '0708700807', 'Z': '6151494543',
  '+': '08083E0808', '-': '0808080808', '!': '00005F0000',
  "'": '0000070000', '.': '0060600000', '?': '0201510906',
  ':': '0036360000', ',': '0050300000', '/': '2010080402',
  '…': '6000600060',
};

const _accents = {
  'É': ('E', 1),
  'È': ('E', -1),
  'À': ('A', -1),
  'Ê': ('E', 0),
  'Ë': ('E', 0),
  'Â': ('A', 0),
  'Ä': ('A', 0),
  'Î': ('I', 0),
  'Ï': ('I', 0),
  'Ô': ('O', 0),
  'Ö': ('O', 0),
  'Û': ('U', 0),
  'Ù': ('U', -1),
  'Ü': ('U', 0),
  'Ç': ('C', 0),
  'Ñ': ('N', 0),
};

final _glyphs = <String, List<int>>{};

/// Colonnes d'un caractère ; les chiffres gardent leur largeur fixe.
List<int> _glyph(String ch) => _glyphs.putIfAbsent(ch, () {
  final hex = _font[ch];
  if (hex == null) return const [0, 0];
  final columns = [
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ];
  if (RegExp('[0-9]').hasMatch(ch)) return columns;
  while (columns.first == 0) {
    columns.removeAt(0);
  }
  while (columns.last == 0) {
    columns.removeLast();
  }
  return columns;
});

/// Largeur d'un texte.
int textWidth(String s) =>
    s.split('').fold(-1, (n, c) => n + _glyph(_accents[c]?.$1 ?? c).length + 1);

/// Motif d'un texte court (rang d'une carte).
List<List<bool>> textMask(String s) {
  final columns = <int>[];
  for (final c in s.split('')) {
    if (columns.isNotEmpty) columns.add(0);
    columns.addAll(_glyph(c));
  }
  return [
    for (var j = 0; j < 7; j++) [for (final b in columns) b >> j & 1 == 1],
  ];
}

/// Agrandit un motif deux fois en gardant des bords nets (scale2x).
List<List<bool>> doubled(List<List<bool>> m) {
  bool at(int y, int x) =>
      y >= 0 && y < m.length && x >= 0 && x < m[y].length && m[y][x];
  final out = <List<bool>>[];
  for (var y = 0; y < m.length; y++) {
    final a = <bool>[];
    final b = <bool>[];
    for (var x = 0; x < m[y].length; x++) {
      final p = m[y][x];
      final up = at(y - 1, x);
      final right = at(y, x + 1);
      final left = at(y, x - 1);
      final down = at(y + 1, x);
      a
        ..add(left == up && left != down && up != right ? up : p)
        ..add(up == right && up != left && right != down ? right : p);
      b
        ..add(down == left && down != right && left != up ? left : p)
        ..add(right == down && right != up && down != left ? down : p);
    }
    out
      ..add(a)
      ..add(b);
  }
  return out;
}
