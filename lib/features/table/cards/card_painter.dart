import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../../app/theme.dart';
import '../../style/style_view.dart';
import 'suit_shapes.dart';

/// Rapport largeur / hauteur d'une carte (format poker 63 × 88 mm).
const double cardAspectRatio = 63 / 88;

/// Dessine une carte en code : face (rang, couleur) ou dos à motif.
/// Aucune image : la carte reste nette à toutes les tailles.
class CardPainter extends CustomPainter {
  /// Crée le peintre. [card] `null` : dos de carte.
  const CardPainter({
    this.card,
    this.dimmed = false,
    this.highlight,
    this.back,
  });

  /// Carte à dessiner, ou `null` pour le dos.
  final Card? card;

  /// Carte grisée (main couchée, carte non utilisée).
  final bool dimmed;

  /// Liseré coloré (carte de la main gagnante).
  final Color? highlight;

  /// Dos personnalisé, en pixels.
  final PixelSprite? back;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final radius = Radius.circular(w * 0.1);
    final rect = RRect.fromRectAndRadius(Offset.zero & size, radius);
    // Ombre légère.
    canvas.drawRRect(
      rect.shift(Offset(0, w * 0.03)),
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.04),
    );
    final c = card;
    if (back case final back? when c == null) {
      back.paint(canvas, Offset.zero & size);
    } else if (c == null) {
      _paintBack(canvas, size, rect);
    } else {
      _paintFace(canvas, size, rect, c);
    }
    if (highlight != null) {
      canvas.drawRRect(
        rect.deflate(w * 0.015),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.06
          ..color = highlight!,
      );
    }
    if (dimmed) {
      canvas.drawRRect(rect, Paint()..color = const Color(0x99000000));
    }
  }

  void _paintFace(Canvas canvas, Size size, RRect rect, Card c) {
    final w = size.width;
    final h = size.height;
    canvas.drawRRect(rect, Paint()..color = AppColors.cardFace);
    canvas.drawRRect(
      rect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, w * 0.012)
        ..color = const Color(0xFFCFCFC4),
    );
    final color = c.suit.isRed ? AppColors.cardRed : AppColors.cardBlack;
    // Coin haut gauche : rang puis couleur.
    final rank = _text(c.rank.display, w * 0.34, color, FontWeight.w800);
    final cornerX = w * 0.08;
    rank.paint(canvas, Offset(cornerX, h * 0.04));
    final small = w * 0.2;
    final paint = Paint()
      ..color = color
      ..isAntiAlias = true;
    paintSuit(
      canvas,
      c.suit,
      Rect.fromLTWH(
        cornerX + (rank.width - small) / 2,
        h * 0.06 + rank.height,
        small,
        small,
      ),
      paint,
    );
    // Grand symbole au centre, légèrement décalé vers le bas-droite pour
    // laisser lire le coin même quand les cartes se chevauchent.
    final big = w * 0.5;
    paintSuit(
      canvas,
      c.suit,
      Rect.fromCenter(
        center: Offset(w * 0.6, h * 0.62),
        width: big,
        height: big,
      ),
      paint,
    );
  }

  void _paintBack(Canvas canvas, Size size, RRect rect) {
    final w = size.width;
    canvas.drawRRect(rect, Paint()..color = AppColors.cardFace);
    final inner = rect.deflate(w * 0.07);
    canvas.drawRRect(inner, Paint()..color = AppColors.cardBack);
    canvas.save();
    canvas.clipRRect(inner);
    // Treillis de losanges.
    final line = Paint()
      ..color = const Color(0x55FFFFFF)
      ..strokeWidth = math.max(0.8, w * 0.018);
    final step = w * 0.16;
    final r = inner.outerRect;
    for (var x = r.left - r.height; x < r.right + r.height; x += step) {
      canvas.drawLine(Offset(x, r.top), Offset(x + r.height, r.bottom), line);
      canvas.drawLine(Offset(x, r.bottom), Offset(x + r.height, r.top), line);
    }
    canvas.restore();
    canvas.drawRRect(
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, w * 0.02)
        ..color = const Color(0xFFE8C26A),
    );
  }

  TextPainter _text(
    String text,
    double fontSize,
    Color color,
    FontWeight weight,
  ) => TextPainter(
    text: TextSpan(
      text: text,
      // Roboto est la police système d'Android ; ailleurs, la police par
      // défaut prend le relais.
      style: TextStyle(
        fontFamily: 'Roboto',
        fontSize: fontSize,
        color: color,
        fontWeight: weight,
        height: 1,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  bool shouldRepaint(CardPainter oldDelegate) =>
      oldDelegate.card != card ||
      oldDelegate.dimmed != dimmed ||
      oldDelegate.highlight != highlight ||
      oldDelegate.back != back;
}
