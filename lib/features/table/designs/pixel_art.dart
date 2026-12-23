import 'package:flutter/widgets.dart';
import 'package:poker_engine/poker_engine.dart';

/// Dessins en pixels du design « console de poche » : un caractère par
/// pixel, `.` pour le vide.
abstract final class PixelArt {
  /// Enseignes.
  static const suits = {
    Suit.hearts: [
      '.##.##.',
      '#######',
      '#######',
      '#######',
      '.#####.',
      '..###..',
      '...#...',
    ],
    Suit.diamonds: [
      '...#...',
      '..###..',
      '.#####.',
      '#######',
      '.#####.',
      '..###..',
      '...#...',
    ],
    Suit.spades: [
      '...#...',
      '..###..',
      '.#####.',
      '#######',
      '#######',
      '...#...',
      '..###..',
    ],
    Suit.clubs: [
      '..###..',
      '..###..',
      '##.#.##',
      '#######',
      '##.#.##',
      '...#...',
      '..###..',
    ],
  };

  /// Œil d'un joueur qui regarde ses cartes.
  static const eye = [
    '...#####...',
    '.##.....##.',
    '#...###...#',
    '#...###...#',
    '.##.###.##.',
    '...#####...',
  ];
}

/// Affiche un dessin en pixels, à bords nets.
class PixelImage extends StatelessWidget {
  /// Crée l'image ; sa hauteur suit ses proportions.
  const PixelImage(
    this.rows, {
    required this.colors,
    required this.width,
    super.key,
  });

  /// Dessin d'une seule couleur (caractère `#`).
  PixelImage.mono(
    this.rows, {
    required Color color,
    required this.width,
    super.key,
  }) : colors = {'#': color};

  /// Lignes de pixels.
  final List<String> rows;

  /// Couleur de chaque caractère.
  final Map<String, Color> colors;

  /// Largeur.
  final double width;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(width, width * rows.length / rows.first.length),
    painter: _PixelPainter(rows, colors),
  );
}

class _PixelPainter extends CustomPainter {
  const _PixelPainter(this.rows, this.colors);

  final List<String> rows;
  final Map<String, Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final px = size.width / rows.first.length;
    final paint = Paint()..isAntiAlias = false;
    for (final (y, row) in rows.indexed) {
      // Les pixels voisins de même couleur sont tracés d'un seul trait.
      var x = 0;
      while (x < row.length) {
        final key = row[x];
        var end = x + 1;
        while (end < row.length && row[end] == key) {
          end++;
        }
        if (colors[key] case final color?) {
          canvas.drawRect(
            Rect.fromLTRB(x * px, y * px, end * px, (y + 1) * px),
            paint..color = color,
          );
        }
        x = end;
      }
    }
  }

  @override
  bool shouldRepaint(_PixelPainter old) =>
      old.rows != rows || old.colors.toString() != colors.toString();
}

/// Cadre aux coins rognés d'un pixel.
class PixelBox extends StatelessWidget {
  /// Crée le cadre.
  const PixelBox({
    required this.color,
    required this.border,
    this.pixel = 3,
    this.padding = EdgeInsets.zero,
    this.child,
    super.key,
  });

  /// Fond.
  final Color color;

  /// Bord.
  final Color border;

  /// Taille d'un pixel.
  final double pixel;

  /// Marge intérieure (le bord s'y ajoute).
  final EdgeInsets padding;

  /// Contenu.
  final Widget? child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _BoxPainter(color, border, pixel),
    child: Padding(padding: padding + EdgeInsets.all(pixel), child: child),
  );
}

class _BoxPainter extends CustomPainter {
  const _BoxPainter(this.color, this.border, this.pixel);

  final Color color;
  final Color border;
  final double pixel;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final p = pixel;
    final edge = Paint()
      ..color = border
      ..isAntiAlias = false;
    canvas
      ..drawRect(Rect.fromLTRB(p, 0, r.right - p, r.bottom), edge)
      ..drawRect(Rect.fromLTRB(0, p, r.right, r.bottom - p), edge)
      ..drawRect(
        r.deflate(p),
        Paint()
          ..color = color
          ..isAntiAlias = false,
      );
  }

  @override
  bool shouldRepaint(_BoxPainter old) =>
      old.color != color || old.border != border || old.pixel != pixel;
}

/// Damier (dos des cartes) ou fine grille (fond de l'écran).
class PixelPattern extends CustomPainter {
  /// Damier de carrés de [cell] pixels logiques.
  const PixelPattern.checker(this.a, this.b, {this.cell = 4}) : grid = false;

  /// Grille d'un trait tous les 4 pixels logiques.
  const PixelPattern.grid(this.a, this.b) : cell = 4, grid = true;

  /// Première couleur (fond de la grille).
  final Color a;

  /// Seconde couleur (traits de la grille).
  final Color b;

  /// Côté d'un carré.
  final double cell;

  /// Grille plutôt que damier.
  final bool grid;

  @override
  void paint(Canvas canvas, Size size) {
    final first = Paint()..color = a;
    final second = Paint()
      ..color = b
      ..isAntiAlias = false;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawRect(Offset.zero & size, first);
    if (grid) {
      for (var y = 3.0; y < size.height; y += cell) {
        canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), second);
      }
      for (var x = 3.0; x < size.width; x += cell) {
        canvas.drawRect(Rect.fromLTWH(x, 0, 1, size.height), second);
      }
    } else {
      for (var y = 0; y * cell < size.height; y++) {
        for (var x = y % 2; x * cell < size.width; x += 2) {
          canvas.drawRect(
            Rect.fromLTWH(x * cell, y * cell, cell, cell),
            second,
          );
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PixelPattern old) =>
      old.a != a || old.b != b || old.cell != cell || old.grid != grid;
}
