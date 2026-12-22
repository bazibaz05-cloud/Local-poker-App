import 'dart:math';

import 'package:poker_engine/poker_engine.dart';

import '../design_widgets.dart' show rankLabel;
import 'raster.dart';

const _suits = {
  Suit.spades: [
    '...#...', '..###..', '.#####.', '#######', '##.#.##', '...#...', //
    '..###..',
  ],
  Suit.hearts: [
    '.##.##.', '#######', '#######', '#######', '.#####.', '..###..', //
    '...#...',
  ],
  Suit.diamonds: [
    '...#...', '..###..', '.#####.', '#######', '.#####.', '..###..', //
    '...#...',
  ],
  Suit.clubs: [
    '..###..', '..###..', '##.#.##', '#######', '##.#.##', '...#...', //
    '..###..',
  ],
};

/// Trèfle en 14 × 14 : agrandi tout seul, le petit perd ses trois lobes et se
/// confond avec un pique.
const _bigClub = [
  '.....####.....',
  '....######....',
  '....######....',
  '....######....',
  '.....####.....',
  '..###.##.###..',
  '.############.',
  '##############',
  '##############',
  '.####.##.####.',
  '..##..##..##..',
  '......##......',
  '.....####.....',
  '....######....',
];

List<List<bool>> _maskOf(List<String> rows) => [
  for (final row in rows) [for (final c in row.split('')) c == '#'],
];

/// Enseigne en 7 × 7.
List<List<bool>> _suitMask(Suit s) => _maskOf(_suits[s]!);

/// Enseigne en 14 × 14.
List<List<bool>> _bigSuitMask(Suit s) =>
    s == Suit.clubs ? _maskOf(_bigClub) : doubled(_suitMask(s));

/// Cartes et jetons, dessinés une fois puis recopiés.
final class Props {
  /// Crée les accessoires, au dos de couleur [back].
  Props({
    required this.back,
    required this.fourColors,
    required this.denominations,
  });

  /// Couleur du dos.
  final int back;

  /// Cartes à quatre couleurs.
  final bool fourColors;

  /// Valeurs des jetons, de la plus grande à la plus petite.
  final List<int> denominations;

  final _cache = <Object, Raster>{};

  int _ink(Suit s) => switch (s) {
    Suit.spades => Ink.black,
    Suit.hearts => Ink.red,
    Suit.clubs => fourColors ? 0x2A7A48 : Ink.black,
    Suit.diamonds => fourColors ? 0x2A62B8 : Ink.red,
  };

  /// Face d'une carte.
  Raster face(Card card, int w, int h) =>
      _cache.putIfAbsent((card, w, h), () => _face(card, w, h));

  Raster _face(Card card, int w, int h) => Raster.draw(w, h, (g) {
    final ink = _ink(card.suit);
    g
      ..rect(1, 0, w - 2, h, Ink.paper)
      ..rect(0, 1, w, h - 2, Ink.paper)
      ..rect(1, h - 1, w - 2, 1, 0xC9B48F)
      ..rect(w - 1, 2, 1, h - 3, 0xE4D3AE);
    final rank = textMask(rankLabel(card.rank));
    final suit = _suitMask(card.suit);
    final bigSuit = _bigSuitMask(card.suit);
    if (w > 30) {
      g
        ..mask(doubled(rank), 3, 3, ink)
        ..mask(suit, 4, 19, ink)
        ..mask(
          [for (final row in doubled(bigSuit)) row.sublist(1)],
          w - 28,
          h - 30,
          ink,
        );
    } else {
      g
        ..mask(rank, 3, 3, ink)
        ..mask(bigSuit, w - 16, h - 17, ink);
    }
  });

  /// Dos d'une carte.
  Raster backOf(int w, int h) => _cache.putIfAbsent(
    ('dos', w, h),
    () => Raster.draw(w, h, (g) {
      g
        ..rect(1, 0, w - 2, h, Ink.paper)
        ..rect(0, 1, w, h - 2, Ink.paper)
        ..rect(2, 2, w - 4, h - 4, back);
      final light = lighter(back, 0.35);
      for (var y = 2; y < h - 2; y++) {
        for (var x = 2; x < w - 2; x++) {
          if ((x + y) % 6 == 0 || (x - y) % 6 == 0) g.rect(x, y, 1, 1, light);
        }
      }
      if (w > 18) {
        g
          ..oval(w / 2, h / 2, 5, 5, Ink.paper)
          ..oval(w / 2, h / 2, 3, 3, back);
      }
      g.rect(1, h - 1, w - 2, 1, 0xC9B48F);
    }),
  );

  /// Carte qui se retourne : [t] 0 de dos, 1 de face.
  void flip(Raster g, Card card, num x, num y, int w, int h, double t) {
    final shown = max(1, px(w * cos(t * pi).abs()));
    final up = sin(t * pi) * 8;
    final left = x + (w - shown) / 2;
    g
      ..withAlpha(shadow, () => g.rect(left + 2, y + h - 1, shown, 3, 0))
      ..image(
        t < 0.5 ? backOf(w, h) : face(card, w, h),
        left,
        y - up,
        w: shown,
        h: h,
      );
  }

  static const _chipColors = [
    (0x33384D, 0xE8B84A),
    (0xE0523E, Ink.paper),
    (0x2F86A8, Ink.paper),
    (0xF1E2BD, 0xC4533F),
    (0x4F8A5A, Ink.paper),
    (0x7A4F9A, 0xE8B84A),
    (0xD98A2E, Ink.paper),
  ];

  /// Couleur et marques du jeton de valeur [value] : les plus petites
  /// valeurs gardent toujours les mêmes couleurs.
  (int, int) _chipColor(int value) {
    final fromLast = denominations.length - 1 - denominations.indexOf(value);
    const order = [3, 2, 1, 0, 4, 5, 6];
    return _chipColors[order[fromLast.clamp(0, order.length - 1)]];
  }

  /// Jetons d'un montant, du plus gros au plus petit. Au-delà de [most]
  /// jetons, les plus petits sont laissés de côté : l'étiquette donne le
  /// montant exact.
  List<int> chips(int amount, {int most = 27}) {
    final out = <int>[];
    var left = amount;
    for (final v in denominations) {
      while (left >= v && out.length < most) {
        out.add(v);
        left -= v;
      }
    }
    return out;
  }

  /// Monnaie de mon tapis : assez de petits jetons pour en soulever une
  /// partie.
  List<int> purse(int amount) {
    final out = <int>[];
    var left = amount;
    for (final v in denominations.reversed) {
      for (var i = 0; i < 2 && left >= 3 * v; i++) {
        out.add(v);
        left -= v;
      }
    }
    return (out..addAll(chips(left, most: 34)))..sort((a, b) => b - a);
  }

  /// Un jeton posé en ([x], [y]) ; [big] : au premier plan.
  void chip(Raster g, int value, num x, num y, {bool big = false}) {
    final w = big ? 16 : 12;
    final h = big ? 8 : 6;
    final t = big ? 3 : 2;
    final sprite = _cache.putIfAbsent(
      ('jeton', value, big),
      () => Raster.draw(w, h + t, (g) {
        final (c, mark) = _chipColor(value);
        g
          ..oval(w / 2, h / 2 + t, w / 2, h / 2, darker(c, 0.45))
          ..rect(0, h / 2, w, t, darker(c));
        for (var i = 1; i < w; i += big ? 5 : 4) {
          g.rect(i, h / 2 + 1, big ? 2 : 1, t + 1, mark);
        }
        g
          ..oval(w / 2, h / 2, w / 2, h / 2, c)
          ..rect(w / 2 - 1, 0, 2, 1, mark)
          ..rect(w / 2 - 1, h - 1, 2, 1, mark)
          ..rect(0, h / 2 - 1, 2, 2, mark)
          ..rect(w - 2, h / 2 - 1, 2, 2, mark)
          ..oval(w / 2, h / 2, w / 2 - 3, h / 2 - 1.6, lighter(c, 0.22));
      }),
    );
    g.image(sprite, px(x - w / 2), px(y - h - t));
  }

  /// Place du jeton [i] dans un tas de [n], par rapport à son centre ;
  /// `row` : 1 pour la rangée de derrière.
  static ({double x, double y, int row}) slot(
    int i,
    int n, {
    bool big = false,
    int perColumn = 8,
  }) {
    final w = big ? 17 : 13;
    final t = big ? 3 : 2;
    final columns = (n / perColumn).ceil();
    final c = i ~/ perColumn;
    final deep = columns > 3;
    final row = deep ? c % 2 : 0;
    return (
      x: (c - (columns - 1) / 2) * (deep ? w * 0.62 : w),
      y: (-(i % perColumn) * t + (deep ? (row == 1 ? 4 : -2) : 0)).toDouble(),
      row: row,
    );
  }

  /// Tas de jetons centré en [x], posé en [y].
  void pile(Raster g, List<int> values, num x, num y, {int perColumn = 8}) {
    final n = values.length;
    final slots = [
      for (var i = 0; i < n; i++) (values[i], slot(i, n, perColumn: perColumn)),
    ];
    g.withAlpha(shadow, () {
      for (var i = 0; i < n; i += perColumn) {
        g.oval(x + slots[i].$2.x + 3, y + slots[i].$2.y - 1, 7, 3, 0);
      }
    });
    for (final row in [0, 1]) {
      for (final (v, s) in slots) {
        if (s.row == row) chip(g, v, x + s.x, y + s.y);
      }
    }
  }
}

/// Opacité des ombres portées.
const shadow = 0.27;

/// Étiquette : nom, puis montant.
void drawPlate(
  Raster g,
  String name,
  String amount,
  num cx,
  num y, {
  bool active = false,
}) {
  final w = textWidth(name) + (amount.isEmpty ? 0 : textWidth(amount) + 4) + 8;
  final x = px(clip(cx - w / 2, 2, max(2, g.width - w - 2)));
  g
    ..withAlpha(0.33, () => g.rect(x + 1, y + 1, w, 12, 0))
    ..rect(x, y, w, 11, active ? Ink.paper : 0x2A1F2C)
    ..rect(x, y, w, 1, active ? 0xFFFFFF : 0x5A4150)
    ..text(name, x + 4, y + 2, active ? 0x3A2030 : Ink.paper);
  if (amount.isNotEmpty) {
    g.text(
      amount,
      x + 8 + textWidth(name),
      y + 2,
      active ? 0xB5342F : 0xFFCF6B,
    );
  }
}

/// Bulle de texte ; [tail] : abscisse de celui qui parle.
void drawBubble(
  Raster g,
  String text,
  num cx,
  num y, {
  required double open,
  required bool hot,
  num? tail,
}) {
  final w = textWidth(text) + 12;
  final h = px(15 * open);
  if (h < 4) return;
  final x = px(clip(cx - w / 2, 2, max(2, g.width - w - 2)));
  final top = px(y);
  final c = hot ? 0xE5533D : Ink.paper;
  g
    ..withAlpha(0.33, () => g.rect(x + 2, top + 2, w, h, 0))
    ..rect(x + 1, top, w - 2, h, c)
    ..rect(x, top + 1, w, h - 2, c)
    ..rect(x + 1, top + h - 2, w - 2, 1, hot ? 0xA93527 : 0xD9C398);
  if (tail != null) {
    final q = clip(tail, x + 5, x + w - 6);
    g
      ..rect(q - 2, top + h, 5, 1, c)
      ..rect(q - 1, top + h + 1, 3, 1, c)
      ..rect(q, top + h + 2, 1, 1, c);
  }
  if (open > 0.8) {
    g.text(text, x + 6, top + 4, hot ? 0xFFF6E2 : 0x3A2030);
  }
}

/// Œil : ce joueur regarde ses cartes.
void drawEye(Raster g, num cx, num cy, {required bool closed}) {
  final x = px(cx);
  final y = px(cy);
  g
    ..rect(x - 8, y - 6, 17, 11, Ink.paper)
    ..rect(x - 7, y - 7, 15, 13, Ink.paper)
    ..rect(x - 1, y + 6, 3, 2, Ink.paper);
  if (closed) {
    g.rect(x - 5, y, 11, 1, 0x3A2030);
    return;
  }
  g
    ..oval(x + 0.5, y, 6, 3.6, 0x3A2030)
    ..oval(x + 0.5, y, 5, 2.6, 0xFFFFFF)
    ..rect(x - 1, y - 2, 3, 4, 0x1F6F78)
    ..rect(x, y - 1, 1, 2, 0x140C1C);
}

/// Repère de petite ou grosse blind.
void drawBlindMark(Raster g, num x, num y, {required bool big}) {
  final c = big ? 0xE8B84A : 0x5FB0CC;
  g
    ..withAlpha(0.33, () => g.rect(x + 1, y + 1, 17, 11, 0))
    ..rect(x + 1, y, 15, 11, c)
    ..rect(x, y + 1, 17, 9, c)
    ..rect(x + 1, y + 10, 15, 1, big ? 0xA8742A : 0x2F6F86)
    ..text(big ? 'GB' : 'PB', x + 3, y + 2, 0x2A1F2C);
}

/// Contour qui clignote autour d'une carte gagnante.
void drawGlow(Raster g, num x, num y, num w, num h, {required bool bright}) {
  final c = bright ? Ink.gold : 0xFFF3C4;
  g
    ..rect(x + 1, y - 2, w - 2, 1, c)
    ..rect(x + 1, y + h + 1, w - 2, 1, c)
    ..rect(x - 2, y + 1, 1, h - 2, c)
    ..rect(x + w + 1, y + 1, 1, h - 2, c)
    ..rect(x - 1, y - 1, 1, 1, c)
    ..rect(x + w, y - 1, 1, 1, c)
    ..rect(x - 1, y + h, 1, 1, c)
    ..rect(x + w, y + h, 1, 1, c);
}
