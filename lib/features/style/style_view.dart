import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../network/protocol/player_style.dart';
import '../table/designs/realistic/raster.dart';
import 'style_art.dart';

/// Image de pixels prête à être peinte, à toute taille, sans attendre de
/// décodage.
final class PixelSprite {
  /// Prépare [raster].
  PixelSprite(Raster raster)
    : width = raster.width,
      height = raster.height,
      _vertices = _verticesOf(raster);

  /// Largeur, en pixels de l'image.
  final int width;

  /// Hauteur, en pixels de l'image.
  final int height;

  final ui.Vertices _vertices;

  /// Un rectangle par suite de pixels voisins de même couleur.
  static ui.Vertices _verticesOf(Raster r) {
    final points = <double>[];
    final colors = <int>[];
    for (var y = 0; y < r.height; y++) {
      for (var x = 0; x < r.width;) {
        final c = r.pixels[y * r.width + x];
        var end = x + 1;
        while (end < r.width && r.pixels[y * r.width + end] == c) {
          end++;
        }
        if (c != 0) {
          // Un léger débord évite des trous entre les rectangles d'une image
          // penchée.
          final (a, b) = (x - 0.04, end + 0.04);
          final (t, u) = (y - 0.04, y + 1.04);
          points.addAll([a, t, b, t, b, u, a, t, b, u, a, u]);
          // Rouge et bleu échangés : l'image est rangée en RGBA.
          final argb =
              (c & 0xFF00FF00) | ((c & 0xFF) << 16) | ((c >> 16) & 0xFF);
          colors.addAll(List.filled(6, argb));
        }
        x = end;
      }
    }
    return ui.Vertices.raw(
      ui.VertexMode.triangles,
      Float32List.fromList(points),
      colors: Int32List.fromList(colors),
    );
  }

  /// Peint l'image dans [rect].
  void paint(Canvas canvas, Rect rect) {
    canvas
      ..save()
      ..translate(rect.left, rect.top)
      ..scale(rect.width / width, rect.height / height)
      ..drawVertices(_vertices, BlendMode.dst, Paint())
      ..restore();
  }

  static final _cache = <Object, PixelSprite>{};

  /// Image déjà préparée pour [key], sinon celle de [draw].
  static PixelSprite cached(Object key, Raster Function() draw) {
    // L'écran de personnalisation peut en essayer beaucoup.
    if (_cache.length > 400) _cache.clear();
    return _cache[key] ??= PixelSprite(draw());
  }

  /// Dos des cartes de [style].
  static PixelSprite back(PlayerStyle style) => cached((
    'dos',
    style[StylePart.back],
    style[StylePart.backColor],
  ), () => Raster.draw(25, 35, (g) => drawCardBack(g, style)));

  /// Jeton de [style] ; voir [drawChip].
  static PixelSprite chip(
    PlayerStyle style, {
    required int color,
    required int mark,
    bool big = false,
  }) => cached((
    'jeton',
    style[StylePart.chip],
    style[StylePart.chipColor],
    color,
    mark,
    big,
  ), () => drawChip(style, color: color, mark: mark, big: big));
}

/// Affiche une image de pixels, à bords nets.
class PixelSpriteView extends StatelessWidget {
  /// Crée la vue ; sans [width], l'image remplit la place.
  const PixelSpriteView(this.sprite, {this.width, super.key});

  /// Image.
  final PixelSprite sprite;

  /// Largeur ; la hauteur suit.
  final double? width;

  @override
  Widget build(BuildContext context) {
    final painter = _SpritePainter(sprite);
    return switch (width) {
      null => CustomPaint(painter: painter, child: const SizedBox.expand()),
      final w => CustomPaint(
        size: Size(w, w * sprite.height / sprite.width),
        painter: painter,
      ),
    };
  }
}

class _SpritePainter extends CustomPainter {
  const _SpritePainter(this.sprite);

  final PixelSprite sprite;

  @override
  void paint(Canvas canvas, Size size) =>
      sprite.paint(canvas, Offset.zero & size);

  @override
  bool shouldRepaint(_SpritePainter old) => old.sprite != sprite;
}

/// Petit visage d'un joueur.
class FaceView extends StatelessWidget {
  /// Crée le visage.
  const FaceView(this.style, {required this.width, super.key});

  /// Apparence.
  final PlayerStyle style;

  /// Côté.
  final double width;

  @override
  Widget build(BuildContext context) => PixelSpriteView(
    PixelSprite.cached(('visage', style), () => drawFace(style)),
    width: width,
  );
}

/// Dos d'une carte personnalisé, qui remplit la place.
class StyledBack extends StatelessWidget {
  /// Crée le dos.
  const StyledBack(this.style, {super.key});

  /// Apparence.
  final PlayerStyle style;

  @override
  Widget build(BuildContext context) =>
      PixelSpriteView(PixelSprite.back(style));
}
