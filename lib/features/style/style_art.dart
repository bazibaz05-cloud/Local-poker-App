import '../../network/protocol/player_style.dart';
import '../table/designs/realistic/raster.dart';
import 'style_looks.dart';

// Visage en 12 × 12, un caractère par pixel. Chaque calque ne donne que ses
// lignes, à partir du rang indiqué.
typedef _Layer = (int, List<String>);

const _Layer _head = (
  2,
  [
    '...ssssss...',
    '..ssssssss..',
    '..ssssssss..',
    '..ssessess..',
    '..ssssssss..',
    '..ssssssss..',
    '..sssmmsss..',
    '...ssssss...',
    '..cccssccc..',
    '.cccccccccc.',
  ],
);

const List<_Layer> _hairs = [
  (1, ['...hhhhhh...', '..hhhhhhhh..', '..hhhhhhhh..', '..h......h..']),
  (
    1,
    [
      '.hhhhhhhhhh.',
      'hhhhhhhhhhhh',
      'hhhh....hhhh',
      '.hh......hh.',
      'hhh......hhh',
      '.hh......hh.',
      'hhh......hhh',
      '.hh......hh.',
      'hhh......hhh',
    ],
  ),
  (
    0,
    [
      '....hhhhh...',
      '..hhhhhhhh..',
      '.hhhhhhhhhh.',
      '.hhhhhhhhhh.',
      '.hhhhh...hh.',
      '.hh.......h.',
    ],
  ),
  (
    1,
    [
      '...hhhhhh...',
      '..hhhhhhhh..',
      '.hhhhhhhhhh.',
      '.hhh....hhh.',
      '.hh......hh.',
      '.hh......hh.',
      '.hh......hh.',
      '.hh......hh.',
      '.hhh....hhh.',
      '.hh......hh.',
      '.hh......hh.',
    ],
  ),
  (0, ['.....hh.....', '.....hh.....', '....hhhh....', '....hhhh....']),
  (
    0,
    [
      '....hhhh....',
      '....hhhh....',
      '...hhhhhh...',
      '..hhhhhhhh..',
      '..hh....hh..',
    ],
  ),
  (
    0,
    [
      '..hhhhhhhh..',
      '.hhhhhhhhhh.',
      'hhhhhhhhhhhh',
      'hhhhhhhhhhhh',
      'hhh......hhh',
      'hhh......hhh',
      '.hh......hh.',
    ],
  ),
  (0, []),
];

const List<_Layer> _beards = [
  (0, []),
  (7, ['...hhhhhh...']),
  (7, ['..h......h..', '..hhhmmhhh..', '...hhhhhh...']),
  (8, ['....hmmh....', '....hhhh....']),
];

const List<_Layer> _accessories = [
  (0, []),
  (4, ['...oo..oo...', '..ow.oo.wo..', '...oo..oo...']),
  (4, ['..kkkkkkkk..', '..kwkkkkwk..', '...kk..kk...']),
  (4, ['..kkkkkkkk..', '......kkk...', '......kkk...']),
  (7, ['.o........o.', '.o........o.']),
];

/// Chapeaux et leurs deux couleurs.
const List<(_Layer, int, int)> _hats = [
  ((0, []), 0, 0),
  (
    (0, ['..aaaaaaaa..', '.aaaaaaaaaa.', '.aaaaaaaaaa.', '..bbbbbbbb..']),
    0x8A6A50,
    0x553B32,
  ),
  (
    (
      0,
      [
        '...aaaaaa...',
        '..a......a..',
        '.a........a.',
        '.a........a.',
        '.a........a.',
        'ab........ba',
        'ab........ba',
        'ab........ba',
      ],
    ),
    0xF3E6CB,
    0x3F8F9A,
  ),
  (
    (0, ['...aa..aa...', '...aaaaaa...', '...bbbbbb...', 'aaaaaaaaaaaa']),
    0xA8743F,
    0x5A3420,
  ),
  (
    (0, ['..aaaaaaaa..', '..aaaaaaaa..', '..bbbbbbbb..', 'aaaaaaaaaaaa']),
    0x2A2A3C,
    0xB5342F,
  ),
  ((0, ['..a..aa..a..', '..aaaaaaaa..', '..aabaabaa..']), 0xF2C14E, 0xC9304A),
  (
    (1, ['...aaaaaa...', '..abaabaaa..', '..aaaaaaaa..', 'aa..........']),
    0xC0353F,
    0xFDF3DC,
  ),
];

/// Nombre de lignes de cheveux cachées par chaque chapeau.
const _covered = [0, 4, 0, 4, 4, 2, 4];

const List<_Layer> _outfits = [
  (0, []),
  (10, ['..ccwrrwcc..', '.cccwrrwccc.']),
  (9, ['..d......d..', '..dddssddd..', '.ccwccccwcc.']),
  (10, ['..ccllllcc..', '.cdcdcdcdcd.']),
  (10, ['..cwcsscyc..', '.yccwccycwc.']),
];

/// Côté du visage de [drawFace].
const faceSize = 12;

/// Petit visage d'un personnage, pour les places et le salon.
Raster drawFace(PlayerStyle style) => Raster.draw(faceSize, faceSize, (g) {
  final top = StyleLooks.color(style, StylePart.outfitColor);
  final (hat, hatColor, hatDetail) = _hats[style[StylePart.hat]];
  final ink = {
    's': StyleLooks.color(style, StylePart.skin),
    'h': StyleLooks.color(style, StylePart.hairColor),
    'c': top,
    'd': darker(top, 0.35),
    'l': lighter(top, 0.35),
    'a': hatColor,
    'b': hatDetail,
    'e': 0x1B1320,
    'k': 0x1B1320,
    'm': 0xA8443C,
    'o': 0xF2C14E,
    'r': 0xC9304A,
    'w': 0xFFFFFF,
    'y': 0xF2C14E,
  };
  void layer(_Layer layer, {int from = 0}) {
    for (final (i, row) in layer.$2.indexed) {
      final y = layer.$1 + i;
      if (y < from) continue;
      for (var x = 0; x < row.length; x++) {
        if (ink[row[x]] case final c?) g.rect(x, y, 1, 1, c);
      }
    }
  }

  layer(_head);
  layer(_outfits[style[StylePart.outfit]]);
  layer(_beards[style[StylePart.beard]]);
  layer(_hairs[style[StylePart.hair]], from: _covered[style[StylePart.hat]]);
  layer(_accessories[style[StylePart.accessory]]);
  layer(hat);
});

// Emblèmes du dos des cartes, en grand puis en petit.
const _emblems = {
  4: (
    [
      '..###...###..',
      '.#####.#####.',
      '#############',
      '#############',
      '#############',
      '.###########.',
      '..#########..',
      '...#######...',
      '....#####....',
      '.....###.....',
      '......#......',
    ],
    ['.#.#.', '#####', '#####', '.###.', '..#..'],
  ),
  5: (
    [
      '......#......',
      '......#......',
      '.....###.....',
      '.....###.....',
      '#############',
      '.###########.',
      '...#######...',
      '...#######...',
      '..####.####..',
      '..##.....##..',
      '.#.........#.',
    ],
    ['..#..', '#####', '.###.', '.###.', '#...#'],
  ),
  6: (
    [
      '...#######...',
      '..#########..',
      '.###########.',
      '.##..###..##.',
      '.##..###..##.',
      '.#####.#####.',
      '..####.####..',
      '...#######...',
      '...#.#.#.#...',
      '...#.#.#.#...',
    ],
    ['.###.', '#.#.#', '#####', '.###.', '.#.#.'],
  ),
  7: (
    [
      '.#.........#.',
      '.##.......##.',
      '.###.....###.',
      '.###########.',
      '#############',
      '###..###..###',
      '###..###..###',
      '#############',
      '#####...#####',
      '.#####.#####.',
      '..#########..',
    ],
    ['#...#', '#####', '#.#.#', '#####', '.###.'],
  ),
};

List<List<bool>> _maskOf(List<String> rows) => [
  for (final row in rows) [for (final c in row.split('')) c == '#'],
];

/// Remplit [g] du dos des cartes de [style], à la taille de l'image.
void drawCardBack(Raster g, PlayerStyle style) {
  final w = g.width;
  final h = g.height;
  final color = StyleLooks.color(style, StylePart.backColor);
  final motif = style[StylePart.back];
  final light = lighter(color, 0.35);
  g
    ..rect(1, 0, w - 2, h, Ink.paper)
    ..rect(0, 1, w, h - 2, Ink.paper)
    ..rect(2, 2, w - 4, h - 4, color);
  bool dotted(int x, int y) => switch (motif) {
    0 => (x + y) % 6 == 0 || (x - y) % 6 == 0,
    1 => (x ~/ 3 + y ~/ 3).isEven,
    2 => (x + y) % 6 < 2,
    3 => x % 4 < 2 && y % 4 < 2 && (x ~/ 4 + y ~/ 4).isEven,
    _ => w > 18 && x % 4 == 0 && y % 4 == 0,
  };
  for (var y = 2; y < h - 2; y++) {
    for (var x = 2; x < w - 2; x++) {
      if (dotted(x, y)) g.rect(x, y, 1, 1, light);
    }
  }
  if (motif == 0 && w > 18) {
    g
      ..oval(w / 2, h / 2, 5, 5, Ink.paper)
      ..oval(w / 2, h / 2, 3, 3, color);
  }
  if (_emblems[motif] case (final big, final small)?) {
    final mask = switch (w) {
      > 34 => doubled(_maskOf(big)),
      > 18 => _maskOf(big),
      _ => _maskOf(small),
    };
    final x = (w - mask.first.length) ~/ 2;
    final y = (h - mask.length) ~/ 2;
    // Un cerne détache l'emblème des points du fond.
    for (final (dx, dy) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
      if (w > 18) g.mask(mask, x + dx, y + dy, color);
    }
    g.mask(mask, x, y, Ink.paper);
  }
  g.rect(1, h - 1, w - 2, 1, 0xC9B48F);
}

/// Jeton vu de trois quarts, de couleur [color] ; [mark] : couleur de ses
/// marques, si le joueur n'en a pas choisi.
Raster drawChip(
  PlayerStyle style, {
  required int color,
  required int mark,
  bool big = false,
}) {
  final w = big ? 16 : 12;
  final h = big ? 8 : 6;
  final t = big ? 3 : 2;
  final m = StyleLooks.markOf(style) ?? mark;
  final light = lighter(color, 0.22);
  final motif = style[StylePart.chip];
  return Raster.draw(w, h + t, (g) {
    final cx = w / 2;
    final cy = h / 2;
    g
      ..oval(cx, cy + t, cx, cy, darker(color, 0.45))
      ..rect(0, cy, w, t, darker(color));
    for (var i = 1; i < w; i += motif == 2 ? 2 : (big ? 5 : 4)) {
      g.rect(i, cy + 1, big && motif != 2 ? 2 : 1, t + 1, m);
    }
    g.oval(cx, cy, cx, cy, color);
    switch (motif) {
      case 1:
        g
          ..oval(cx, cy, cx - 1, cy - 0.7, m)
          ..oval(cx, cy, cx - 3, cy - 1.6, color);
      case 2:
        for (var x = 0; x < w; x++) {
          for (var y = 0; y < h; y++) {
            final inside = g.pixels[y * w + x] != 0 && y <= cy + 1;
            if (inside && (x ~/ 2 + y).isEven) g.rect(x, y, 1, 1, m);
          }
        }
        g.oval(cx, cy, cx - 3, cy - 1.6, light);
      case 3:
        g
          ..oval(cx, cy, cx - 2, cy - 1, light)
          ..rect(cx - (big ? 4 : 3), cy - 0.5, big ? 8 : 6, 1, m)
          ..rect(cx - 1, cy - (big ? 3 : 2), 2, big ? 6 : 4, m)
          ..rect(cx - 2, cy - 1, 4, 2, m);
      case 4:
        g.oval(cx, cy, cx - 2, cy - 1, m);
      default:
        g
          ..rect(cx - 1, 0, 2, 1, m)
          ..rect(cx - 1, h - 1, 2, 1, m)
          ..rect(0, cy - 1, 2, 2, m)
          ..rect(w - 2, cy - 1, 2, 2, m)
          ..oval(cx, cy, cx - 3, cy - 1.6, light);
    }
  });
}
